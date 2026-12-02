extends SceneTree
## Exercises authored FP camera motion and the chain through the Training Ground equip and input routes.

const Game := preload("res://scenes/game/main.tscn")
const Items := preload("res://script/items/items.gd")
const AttackAnimation := preload("res://script/combat/attack_animation.gd")
const MeleeSweep := preload("res://scenes/player/melee_sweep.gd")
const FLAIL := "penitent_flail"
const CAMERA_WEAPONS := ["oath_blade", "vigil_greatsword", "pilgrim_cudgel", "grave_hatchet", FLAIL]
const LIGHTS: Array[StringName] = [&"light", &"light_2", &"light_3", &"light_4", &"light"]
const HEAVIES: Array[StringName] = [&"heavy", &"heavy_2", &"heavy"]
const OVERHEAD := &"heavy_3"
const SHARED_WINDUP := &"charge"
const SHARED_SPIN := &"charge_spin"
const STEP := 1.0 / 120.0

var _game: Node3D
var _player: CharacterBody3D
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
	for base_id: String in CAMERA_WEAPONS:
		if not _equip(base_id):
			continue
		await _check_camera(base_id, false)
		await _check_camera(base_id, true)
	if _equip(FLAIL):
		_check_chain()
		var spin_rig := _player._weapon._main_pose.get_parent().duplicate() as Node3D
		root.add_child(spin_rig)
		_check_spin_fluidity(spin_rig)
		spin_rig.free()
		await _check_walking_chain()
		for sprinting: bool in [false, true]:
			await _check_gait_stability(sprinting, false)
			await _check_gait_stability(sprinting, true)
		await _check_windups()
		await _check_flail_surfaces()
		await _check_flail_inputs()
	_game.free()
	await process_frame
	print("Flail and weapon camera: %d checks, %d failures" % [_checks, _failures])
	quit(int(_failures > 0))


func _equip(base_id: String) -> bool:
	var item := Items.training_weapon_preview(base_id)
	if not _check(not item.is_empty(), "%s is available through the Training Ground weapon list" % base_id):
		return false
	_player.update_equipment({"main_hand": item})
	return _check(_player.weapon_type == item.type, "%s equips its weapon family" % base_id)


func _reset_pose() -> void:
	_player.place_at(_game.training_ground.spawn_position, -0.48, -0.08)
	_player.restore_full()


func _check_camera(base_id: String, heavy: bool) -> void:
	_reset_pose()
	await _ticks(3)
	var aim: Basis = _player.get_aim_transform().basis
	var label := "%s %s" % [base_id, "heavy" if heavy else "light"]
	var authored_peak := 0.0
	var rendered_peak := 0.0
	var aim_aligned := true
	var released := false
	_mouse(true)
	if not heavy:
		_mouse(false)
	for tick in 210:
		await _ticks(1)
		if heavy and base_id == FLAIL and _player.attack_charge_fraction() >= 0.999:
			_mouse(false)
		released = released or _player._clip_released
		aim_aligned = aim_aligned and _player.get_aim_transform().basis.is_equal_approx(aim)
		if _player._strike_pending and not _player._charging_attack:
			var authored: Quaternion = _player.camera._weapon_motion
			var rendered: Quaternion = (aim.inverse() * _player.camera.global_basis).get_rotation_quaternion()
			authored_peak = maxf(authored_peak, authored.angle_to(Quaternion.IDENTITY))
			rendered_peak = maxf(rendered_peak, rendered.angle_to(Quaternion.IDENTITY))
		elif released and _player._attack_timer <= 0.0:
			break
	_mouse(false)
	_check(released and authored_peak > deg_to_rad(0.35) and rendered_peak > deg_to_rad(0.35),
		"%s drives an authored camera turn during the actual swing" % label)
	_check(aim_aligned, "%s leaves gameplay aim fixed" % label)
	await _ticks(14)
	_check(_player.camera._weapon_motion.is_equal_approx(Quaternion.IDENTITY)
		and _player.camera.global_basis.is_equal_approx(aim), "%s recovers to the neutral camera" % label)


func _check_chain() -> void:
	_reset_pose()
	var view: Node3D = _player._weapon
	var chain: Node3D = view._main_flail
	var guide: Node3D = view._main_flail_guide
	if not _check(is_instance_valid(chain) and is_instance_valid(guide), "Equipped flail resolves its chain and head guide"):
		return
	var aim: Transform3D = _player.get_aim_transform()
	var animator: AnimationPlayer = view._main_animation
	var marks := AttackAnimation.read(animator.get_animation(&"light"))
	if not _check(marks != null, "Flail opener has an authored active trace"):
		return
	var points: PackedVector3Array = view.sample_blade(&"light", marks.impact, aim, false, false, true)
	var anchor := chain.get_node("ChainAnchor") as Marker3D
	var head := chain.get_node("Head") as Node3D
	var trace_root := head.get_node("TraceRoot") as Marker3D
	var trace_tip := head.get_node("TraceTip") as Marker3D
	var guide_local := chain.to_local(guide.global_position)
	var live_pose := chain.global_transform
	chain.reset_chain()
	chain.update_chain(STEP, guide_local, true)
	var guided: PackedVector3Array = chain.contact_geometry(chain.global_transform, guide_local)
	_check(guided.size() == 5 and guided[0].is_equal_approx(trace_root.global_position)
		and guided[1].is_equal_approx(trace_tip.global_position),
		"Guided combat points coincide with both markers on the rendered head")
	# Remove the render socket's sway before comparing to the gameplay sample.
	var rest := Transform3D(Basis.from_euler(view._main_angle).scaled_local(view._main_scale), view._main_origin)
	var socket: Node3D = view._main_socket
	var gameplay_from_render := aim * view.transform * rest * socket.global_transform.affine_inverse()
	_check(points.size() == 5 and points[2].is_equal_approx(points[0]) and points[3].is_equal_approx(points[1])
		and points[0].is_equal_approx(gameplay_from_render * trace_root.global_position)
		and points[1].is_equal_approx(gameplay_from_render * trace_tip.global_position),
		"Equipped damage and terrain traces sample the same moving head as the render pose")

	chain.reset_chain()
	chain.update_chain(STEP, Vector3.ZERO, false)
	var hanging := head.global_position - anchor.global_position
	chain.global_position += Vector3(0.24, 0.0, 0.0)
	for tick in 8:
		chain.update_chain(STEP, Vector3.ZERO, false)
	var moving := head.global_position - anchor.global_position
	_check(hanging.y < -0.25 and moving.distance_to(hanging) > 0.025,
		"The freely simulated chain hangs down and the head swings relative to a moving handle")
	_check(_links_connected(chain),
		"The rendered links stay connected from the handle to the flail head at their authored lengths")
	chain.global_transform = live_pose
	chain.reset_chain()
	_reset_pose()


func _links_connected(chain: Node3D) -> bool:
	var anchor := chain.get_node("ChainAnchor") as Node3D
	var head := chain.get_node("Head") as Node3D
	var link_end := anchor.global_position
	for link: Node3D in chain.get_node("Links").get_children():
		var half_link := link.global_basis.y * float(chain.LINK_LENGTH) * 0.5
		if link_end.distance_to(link.global_position - half_link) >= 0.002:
			return false
		link_end = link.global_position + half_link
	var head_eye := head.global_position - head.global_basis.y * float(chain.HEAD_EYE_OFFSET)
	return link_end.distance_to(head_eye) < 0.002


func _check_walking_chain() -> void:
	_reset_pose()
	await _ticks(48)
	var chain: Node3D = _player._weapon._main_flail
	var anchor := chain.get_node("ChainAnchor") as Node3D
	var head := chain.get_node("Head") as Node3D
	var forward: Vector3 = -_player.get_aim_transform().basis.z
	forward.y = 0.0
	forward = forward.normalized()
	var rest_offset := (head.global_position - anchor.global_position).dot(forward)
	var head_reach := head.global_position.distance_to(anchor.global_position)
	var walk_speed := 0.0
	var greatest_lag := 0.0
	Input.action_press("forward")
	for tick in 30:
		await _ticks(1)
		walk_speed = maxf(walk_speed, _player.velocity.dot(forward))
		var offset := (head.global_position - anchor.global_position).dot(forward) - rest_offset
		greatest_lag = maxf(greatest_lag, -offset)
	Input.action_release("forward")
	var braking_offset := INF
	var stopped_overrun := 0.0
	for tick in 36:
		await _ticks(1)
		var offset := (head.global_position - anchor.global_position).dot(forward) - rest_offset
		var speed := absf(_player.velocity.dot(forward))
		if speed < walk_speed * 0.10 and braking_offset == INF:
			braking_offset = offset
		if speed < 0.02:
			stopped_overrun = maxf(stopped_overrun, offset)
	_check(walk_speed > 1.0 and greatest_lag > head_reach * 0.07 and greatest_lag < head_reach * 0.60,
		"The head trails the handle without swinging its full reach on walk startup (%.3f m)" % greatest_lag)
	_check(stopped_overrun > head_reach * 0.06 and stopped_overrun - braking_offset > head_reach * 0.07
		and stopped_overrun < head_reach * 0.60,
		"The head carries through the braking step within a bounded arc (%.3f m at braking, %.3f m after)" % [
			braking_offset, stopped_overrun])
	_reset_pose()


func _check_gait_stability(sprinting: bool, passing_well: bool) -> void:
	_reset_pose()
	if not passing_well:
		_player.place_at(_game.training_ground.spawn_position)
	await _ticks(48)
	var eye: Camera3D = _player.camera
	var chain: Node3D = _player._weapon._main_flail
	var anchor := chain.get_node("ChainAnchor") as Marker3D
	var head := chain.get_node("Head") as Node3D
	var highest_head := -INF
	var settled_horizontal_travel := 0.0
	var previous_position := Vector3.ZERO
	var previous_step := Vector3.ZERO
	var previous_rotation := Quaternion.IDENTITY
	var fastest_turn := 0.0
	var sharpest_step_change := 0.0
	var slowest_speed := INF
	var smallest_clearance_scale := 1.0
	var linked := true
	Input.action_press("forward")
	if sprinting:
		Input.action_press("sprint")
	for tick in 88:
		await _ticks(1)
		# Ignore intentional shrinking near the well when measuring the chain's own motion.
		var head_offset := (head.global_position - anchor.global_position) / chain.global_basis.y.length()
		var position := eye.global_basis.inverse() * head_offset
		var rotation := (eye.global_basis.inverse() * head.global_basis).orthonormalized().get_rotation_quaternion()
		var travel := position - previous_position
		if tick >= 32:
			highest_head = maxf(highest_head, position.y)
			fastest_turn = maxf(fastest_turn, previous_rotation.angle_to(rotation))
			sharpest_step_change = maxf(sharpest_step_change, travel.distance_to(previous_step))
			slowest_speed = minf(slowest_speed, _player.velocity.slide(Vector3.UP).length())
			smallest_clearance_scale = minf(smallest_clearance_scale, _player._weapon_sway._rendered_scale)
			linked = linked and _links_connected(chain)
		if tick >= 57:
			settled_horizontal_travel = maxf(settled_horizontal_travel, position.slide(Vector3.UP).length())
		previous_position = position
		previous_step = travel
		previous_rotation = rotation
	Input.action_release("sprint")
	Input.action_release("forward")
	var gait := "Sprint" if sprinting else "Walk"
	var route := "%s past the well" % gait if passing_well else "%s across open floor" % gait
	var tested_clearance := smallest_clearance_scale < 0.95 if passing_well else smallest_clearance_scale > 0.99
	_check(slowest_speed > (4.8 if sprinting else 3.6) and linked and tested_clearance,
		"%s keeps the flail connected at travel speed (%.2f m/s, minimum clearance scale %.2f)" % [
			route, slowest_speed, smallest_clearance_scale])
	_check(highest_head < -0.28 and settled_horizontal_travel < 0.24 and sharpest_step_change < 0.015,
		"%s keeps the head hanging and settles without abrupt steps (%.3f m highest, %.3f m swing, %.3f m abrupt step)" % [
			route, highest_head, settled_horizontal_travel, sharpest_step_change])
	_check(fastest_turn < deg_to_rad(12.0),
		"%s keeps the trailing head from flipping (%.1f° peak turn per physics tick)" % [route, rad_to_deg(fastest_turn)])
	_reset_pose()


func _check_windups() -> void:
	var view: Node3D = _player._weapon
	var wrist := view._main_pose.get_node("RightWrist") as Node3D
	var chain: Node3D = view._main_flail
	var head := chain.get_node("Head") as Node3D
	var eye: Camera3D = _player.camera
	for stage in [1, 2, 3]:
		_reset_pose()
		await _ticks(48)
		_player._next_chain_stage = stage
		_player._chain_time_left = 1.0
		var ready_wrist := eye.to_local(wrist.global_position)
		var ready_head := eye.to_local(head.global_position)
		var ready_haft := (eye.global_basis.inverse() * chain.global_basis.y).normalized()
		var aim: Basis = _player.get_aim_transform().basis
		var wind_in: Animation = view._main_animation.get_animation(SHARED_WINDUP)
		var spin_start := wind_in.get_marker_time(&"Spin Start") / wind_in.length
		var early_head_travel := -1.0
		_mouse(true)
		for tick in 150:
			await _ticks(1)
			var phase: float = view.rendered_charge_fraction()
			if early_head_travel < 0.0 and phase >= spin_start * 0.15:
				early_head_travel = eye.to_local(head.global_position).distance_to(ready_head)
			if phase >= spin_start * 0.54:
				break
		var wrist_travel := eye.to_local(wrist.global_position) - ready_wrist
		var head_travel := eye.to_local(head.global_position).distance_to(ready_head)
		var current_haft := (eye.global_basis.inverse() * chain.global_basis.y).normalized()
		_check(view._main_animation.current_animation == SHARED_WINDUP and _player._charging_attack
			and not _player._clip_released and view.rendered_charge_fraction() < spin_start
			and _player.get_aim_transform().basis.is_equal_approx(aim),
			"Flail heavy %d reaches the common wind-up pose before the spin with aim fixed" % stage)
		_check(wrist_travel.x > 0.08 and wrist_travel.y > 0.05 and ready_haft.angle_to(current_haft) > deg_to_rad(16.0),
			"Flail heavy %d loads to the right with the shared grip height and haft angle (%s)" % [stage, wrist_travel])
		_check(early_head_travel >= 0.0 and early_head_travel < head_travel * 0.65 and head_travel > 0.20,
			"Flail wind-up %d builds its head excursion before spinning (%.3f m early, %.3f m at mid-windup)" % [
				stage, early_head_travel, head_travel])
		_mouse(false)
	_reset_pose()


func _check_spin_fluidity(rig: Node3D) -> void:
	const HALF_TURN_SAMPLES := 40
	const SAMPLE_COUNT := 2 * HALF_TURN_SAMPLES
	const MAX_ACCELERATION := 42.0
	var animator := rig.get_node(^"AnimationPlayer") as AnimationPlayer
	var wrist := rig.get_node(^"Pose/RightWrist") as Node3D
	var skeleton := rig.get_node(^"Pose/ForgedModel/Sleeve Armature/Skeleton3D") as Skeleton3D
	var elbow := skeleton.find_bone("Right Elbow")
	var length := animator.get_animation(SHARED_SPIN).length
	var step := length / SAMPLE_COUNT
	var wrists := PackedVector3Array()
	var elbows := PackedVector3Array()
	animator.play(SHARED_SPIN)
	for index in SAMPLE_COUNT:
		animator.seek(index * step, true, true)
		wrists.append(rig.to_local(wrist.global_position))
		elbows.append(rig.to_local(skeleton.to_global(skeleton.get_bone_global_pose(elbow).origin)))
	var wrist_peak := _peak_spin_acceleration(wrists, step)
	var elbow_peak := _peak_spin_acceleration(elbows, step)
	_check(maxf(wrist_peak, elbow_peak) < MAX_ACCELERATION,
		"The held flail grip and elbow travel smoothly through the orbit and wrap (%.1f / %.1f m/s² peak)" % [
			wrist_peak, elbow_peak])
	var shortest_forearm := INF
	var longest_forearm := 0.0
	var widest_turn := 0.0
	for index in SAMPLE_COUNT:
		var forearm := wrists[index] - elbows[index]
		var opposite := (index + HALF_TURN_SAMPLES) % SAMPLE_COUNT
		var opposite_forearm := wrists[opposite] - elbows[opposite]
		shortest_forearm = minf(shortest_forearm, forearm.length())
		longest_forearm = maxf(longest_forearm, forearm.length())
		widest_turn = maxf(widest_turn, forearm.angle_to(opposite_forearm))
	_check(widest_turn >= deg_to_rad(24.0) and longest_forearm - shortest_forearm < 0.01,
		"The forearm pivots through the held spin at a steady length (%.1f° turn, %.3f m length variation)" % [
			rad_to_deg(widest_turn), longest_forearm - shortest_forearm])


func _peak_spin_acceleration(samples: PackedVector3Array, step: float) -> float:
	var peak := 0.0
	for index in samples.size():
		var incoming := samples[index] - samples[posmod(index - 1, samples.size())]
		var outgoing := samples[(index + 1) % samples.size()] - samples[index]
		peak = maxf(peak, incoming.distance_to(outgoing) / (step * step))
	return peak


func _check_flail_surfaces() -> void:
	var stand := Vector3(0.0, 0.08, 1.0)
	var wall := StaticBody3D.new()
	wall.collision_layer = MeleeSweep.WORLD_LAYER
	wall.collision_mask = 0
	var collider := CollisionShape3D.new()
	var slab := BoxShape3D.new()
	slab.size = Vector3(3.0, 2.35, 0.08)
	collider.shape = slab
	wall.add_child(collider)
	_game.training_ground.add_child(wall)
	_game._set_training_melee_contact_preset(true, false)
	var view: Node3D = _player._weapon
	var timing := AttackAnimation.read(view.attack_animation(false, 1))
	for distance: float in [0.35, 1.52]:
		_player.place_at(stand)
		_player.restore_full()
		wall.global_position = stand + Vector3(0.0, 1.16, -distance - slab.size.z * 0.5)
		await _ticks(5)
		_mouse(true)
		_mouse(false)
		var contact_time := -1.0
		for tick in 150:
			await _ticks(1)
			if view._rebound != null:
				contact_time = view._display_phase * timing.length
				break
			if _player._clip_released and not _player._strike_pending:
				break
		var within_window: bool = contact_time >= timing.trace_start - 0.001 and contact_time <= timing.trace_end + 0.001
		var expected: bool = within_window if distance > 1.0 else contact_time < 0.0 and _player._clip_released
		_check(expected,
			"The flail head only stops if it reaches the wall at %.2f m during the cut" % distance)
	wall.free()


func _check_flail_inputs() -> void:
	_game.training_roster.present()
	_game._spawn_training_enemy(0)
	_game._close_training_roster()
	await _ticks(3)
	var target: CharacterBody3D
	for actor in _game._training_actors.get_children():
		if actor is CharacterBody3D:
			target = actor
			break
	if not _check(is_instance_valid(target), "Training Ground provides a stationary flail target"):
		return
	target.global_position = Vector3(0.0, 0.08, -3.0)
	target.reset_physics_interpolation()
	target.set_physics_process(false)
	target.max_health = 1000.0
	target.health = 1000.0
	var feet := target.global_position + Vector3(0.0, 0.06, 1.47)
	var aim: Vector3 = (target.aim_point() - feet - Vector3.UP * 1.56).normalized()
	_player.place_at(feet, atan2(-aim.x, -aim.z), asin(aim.y))
	_player.restore_full()
	_player.stats.crit_chance = 0.0
	await _ticks(2)
	var swings: Array[StringName] = []
	var hits: Array[StringName] = []
	var record_swing := func(_message: String, cue: String) -> void:
		if cue == "swing":
			swings.append(_player._strike_animation)
	var record_hit := func(actor: Node3D, _amount: float, _critical: bool) -> void:
		if actor == target:
			hits.append(_player._strike_animation)
	_player.feedback.connect(record_swing)
	_player.struck.connect(record_hit)
	for index in LIGHTS.size():
		await _wait_for_input()
		_mouse(true)
		_mouse(false)
		if not await _wait_for_swing(swings, index + 1):
			break
	_check(swings == LIGHTS, "Quick taps play the four flail lights and wrap to the first")
	await _wait_for_input()
	for clip in LIGHTS.slice(0, 4):
		_check(hits.has(clip), "%s head strikes the real Training Ground target" % clip)

	swings.clear()
	hits.clear()
	_player.place_at(feet, atan2(-aim.x, -aim.z), asin(aim.y))
	_player.restore_full()
	await _ticks(2)
	for index in HEAVIES.size():
		await _wait_for_input()
		var mana_before: float = _player.mana
		_mouse(true)
		await _wait_for_full_charge()
		await _ticks(18)
		_check(_player.attack_charge_fraction() >= 0.999 and not _player._clip_released
			and swings.size() == index and _player.mana >= mana_before - 0.001,
			"Flail hold %d stays charged until release and spends no Mana while held" % [index + 1])
		_mouse(false)
		if not await _wait_for_swing(swings, index + 1):
			break
	_check(swings == HEAVIES, "Charged flail releases alternate heavy one and heavy two, then return to one")
	await _wait_for_input()
	_check(hits.has(&"heavy") and hits.has(&"heavy_2"),
		"Both charged head paths strike the real Training Ground target")

	swings.clear()
	_reset_pose()
	await _ticks(2)
	_player._next_chain_stage = 4
	_player._chain_time_left = 1.0
	_mouse(true)
	await _wait_for_full_charge()
	_mouse(false)
	await _wait_for_swing(swings, 1)
	_check(swings == [&"heavy"], "Flail light slot four can release the first heavy")

	swings.clear()
	_reset_pose()
	await _ticks(2)
	_player._next_chain_stage = 4
	_player._chain_time_left = 1.0
	_mouse(true)
	for tick in 55:
		await _ticks(1)
		if _player.attack_charge_fraction() > 0.20:
			break
	_mouse(false)
	var released := await _wait_for_swing(swings, 1)
	_check(released and swings[0] == &"light_4", "Releasing the flail windup early keeps its queued light slot")

	var opener_poses := await _check_continuous_spin(feet, aim, swings, hits)
	await _check_flail_overhead_charge(feet, aim, swings, hits, opener_poses)
	await _check_spin_interruptions(swings)
	_player.feedback.disconnect(record_swing)
	_player.struck.disconnect(record_hit)
	_check_offhand()


func _check_flail_overhead_charge(feet: Vector3, aim: Vector3, swings: Array[StringName],
		hits: Array[StringName], opener_poses: PackedVector3Array) -> void:
	swings.clear()
	hits.clear()
	_player.place_at(feet, atan2(-aim.x, -aim.z), asin(aim.y))
	_player.restore_full()
	await _ticks(2)
	for index in 2:
		await _wait_for_input()
		_mouse(true)
		_mouse(false)
		if not await _wait_for_swing(swings, index + 1):
			break

	await _wait_for_input()
	_mouse(true)
	await _wait_for_full_charge()
	await _ticks(2)
	var view: Node3D = _player._weapon
	var animator: AnimationPlayer = view._main_animation
	if _check(_player.attack_charge_fraction() >= 0.999 and animator.current_animation == SHARED_SPIN,
			"Holding after two flail lights readies the overhead with the common spin"):
		var duration := animator.get_animation(SHARED_SPIN).length
		var poses := await _check_held_spin(3, duration, _player.get_aim_transform().basis)
		_check_spin_match(3, opener_poses, poses)
	_mouse(false)
	await _wait_for_swing(swings, 3)
	_check(swings == [&"light", &"light_2", OVERHEAD], "Two flail taps and a charged release play the overhead cut")
	await _wait_for_input()
	_check(hits.count(OVERHEAD) == 1 and _player._next_chain_stage == 1,
		"The overhead head hits the Training Ground target once and returns the combo to slot one")

	if not _check(animator.has_animation(OVERHEAD), "Overhead flail release has its own clip"):
		return
	var timing := AttackAnimation.read(animator.get_animation(OVERHEAD))
	if not _check(timing != null, "Overhead flail release has a valid trace window"):
		return
	var eye := Transform3D.IDENTITY
	var start := Vector3.ZERO
	var finish := Vector3.ZERO
	var left := INF
	var right := -INF
	for index in 9:
		var time := lerpf(timing.trace_start, timing.trace_end, float(index) / 8.0)
		var points: PackedVector3Array = view.sample_blade(OVERHEAD, time, eye)
		var center := (points[0] + points[1]) * 0.5
		if index == 0:
			start = center
		finish = center
		left = minf(left, center.x)
		right = maxf(right, center.x)
	var drop := start.y - finish.y
	_check(drop > 0.25 and right - left < drop * 0.5,
		"The overhead trace travels predominantly downward (%.2f m drop, %.2f m across)" % [drop, right - left])


func _check_continuous_spin(feet: Vector3, aim: Vector3, swings: Array[StringName],
		hits: Array[StringName]) -> PackedVector3Array:
	var view: Node3D = _player._weapon
	var animator: AnimationPlayer = view._main_animation
	var chain: Node3D = view._main_flail
	var anchor := chain.get_node("ChainAnchor") as Node3D
	var head := chain.get_node("Head") as Node3D
	var eye: Camera3D = _player.camera
	var heavy_ability: AbilityDefinition = _player._weapon_attack_ability(true)
	if not _check(animator.has_animation(SHARED_SPIN), "The flail has a shared held-spin clip"):
		return PackedVector3Array()
	var duration := animator.get_animation(SHARED_SPIN).length
	var opener_poses := PackedVector3Array()
	for stage: int in [1, 2]:
		var heavy := HEAVIES[stage - 1]
		for release_phase: float in [0.23, 0.68]:
			_player.place_at(feet, atan2(-aim.x, -aim.z), asin(aim.y))
			_player.restore_full()
			await _ticks(4)
			_player._next_chain_stage = stage
			_player._chain_time_left = 1.0
			swings.clear()
			hits.clear()
			var mana_before: float = _player.mana
			var aim_basis: Basis = _player.get_aim_transform().basis
			_mouse(true)
			var spin_before_ready := false
			for tick in 180:
				await _ticks(1)
				var charge: float = _player.attack_charge_fraction()
				if charge >= 0.999:
					break
				spin_before_ready = spin_before_ready or animator.current_animation == SHARED_SPIN
			for tick in 60:
				await _ticks(1)
				if animator.current_animation == SHARED_SPIN:
					break
			if not _check(animator.current_animation == SHARED_SPIN, "Flail heavy %d enters the common spin while held" % stage):
				_mouse(false)
				continue
			_check(spin_before_ready, "Flail heavy %d starts to orbit during the wind-up, before readiness" % stage)
			if release_phase < 0.5:
				var held_poses := await _check_held_spin(stage, duration, aim_basis)
				if stage == 1:
					opener_poses = held_poses
				else:
					_check_spin_match(stage, opener_poses, held_poses)

			for tick in ceili(duration * 2.0 * Engine.physics_ticks_per_second):
				var fraction := animator.current_animation_position / duration
				if absf(wrapf(fraction - release_phase, -0.5, 0.5)) < 0.05:
					break
				await _ticks(1)
			var at := animator.current_animation_position / duration
			_check(absf(wrapf(at - release_phase, -0.5, 0.5)) < 0.05 and _player._charging_attack
				and swings.is_empty() and hits.is_empty() and is_equal_approx(_player.mana, mana_before)
				and _player._ability_runtime.remaining(heavy_ability) <= 0.00001
				and _player.get_aim_transform().basis.is_equal_approx(aim_basis),
				"Flail heavy %d at phase %.2f has no hit, Mana spend, cooldown or aim drift while held" % [stage, at])

			var last_head := eye.to_local(head.global_position)
			var reach := head.global_position.distance_to(anchor.global_position)
			var biggest_step := 0.0
			var linked := true
			_mouse(false)
			for tick in 120:
				await _ticks(1)
				var current_head := eye.to_local(head.global_position)
				biggest_step = maxf(biggest_step, current_head.distance_to(last_head))
				last_head = current_head
				linked = linked and _links_connected(chain)
				if _player._clip_released:
					break
			_check(_player._clip_released and linked and biggest_step < reach * 0.5,
				"Flail heavy %d exits phase %.2f continuously before the trace (largest head step %.3f m)" % [
					stage, at, biggest_step])
			_check(absf(mana_before - _player.mana - heavy_ability.mana_cost) < 0.15
				and _player._ability_runtime.remaining(heavy_ability) > 0.0,
				"Flail heavy %d commits its Mana and cooldown when the cut begins" % stage)
			await _wait_for_input()
			_check(swings == [heavy] and hits.count(heavy) == 1,
				"Flail heavy %d released from phase %.2f makes one physical target hit" % [stage, at])
	return opener_poses


func _check_spin_match(stage: int, opener_poses: PackedVector3Array, held_poses: PackedVector3Array) -> void:
	if opener_poses.is_empty():
		return
	var greatest_separation := 0.0
	for index in opener_poses.size():
		greatest_separation = maxf(greatest_separation, opener_poses[index].distance_to(held_poses[index]))
	_check(greatest_separation < 0.10,
		"Flail heavy %d matches the opener's posed grip and head at quarter turns (%.3f m apart)" % [stage, greatest_separation])


func _check_held_spin(stage: int, duration: float, aim_basis: Basis) -> PackedVector3Array:
	var view: Node3D = _player._weapon
	var animator: AnimationPlayer = view._main_animation
	var chain: Node3D = view._main_flail
	var anchor := chain.get_node(^"ChainAnchor") as Node3D
	var head := chain.get_node(^"Head") as Node3D
	var wrist := view._main_pose.get_node(^"RightWrist") as Node3D
	var eye: Camera3D = _player.camera
	var lens := Vector2(16.0 / 9.0, 1.0) * tan(deg_to_rad(eye.fov * 0.5))
	var first_haft := (eye.global_basis.inverse() * chain.global_basis.y).normalized()
	var haft_travel := 0.0
	var grip_min := Vector2.INF
	var grip_max := -Vector2.INF
	var head_left := INF
	var head_right := -INF
	var visible_samples := 0
	var lead_samples := PackedVector3Array()
	var closest_phases := PackedFloat32Array([1.0, 1.0, 1.0, 1.0])
	var posed_landmarks := PackedVector3Array()
	posed_landmarks.resize(closest_phases.size() * 2)
	var stays_held := true
	var continuous_chain := true
	for tick in ceili(duration * 3.25 * Engine.physics_ticks_per_second):
		await _ticks(1)
		lead_samples.append(aim_basis.inverse() * (head.global_position - anchor.global_position))
		stays_held = stays_held and _player._charging_attack and not _player._clip_released
		continuous_chain = continuous_chain and _links_connected(chain)
		var grip_pose := eye.to_local(wrist.global_position)
		var head_pose := eye.to_local(head.global_position)
		var grip := Vector2(grip_pose.x, grip_pose.y)
		grip_min = grip_min.min(grip)
		grip_max = grip_max.max(grip)
		var haft := (eye.global_basis.inverse() * chain.global_basis.y).normalized()
		haft_travel = maxf(haft_travel, first_haft.angle_to(haft))
		if head_pose.z < -eye.near:
			var projected := Vector2(head_pose.x, head_pose.y) / (-head_pose.z * lens)
			if absf(projected.x) < 1.0 and absf(projected.y) < 1.0:
				visible_samples += 1
				head_left = minf(head_left, projected.x)
				head_right = maxf(head_right, projected.x)
		var progress := animator.current_animation_position / duration
		for index in closest_phases.size():
			var distance := absf(progress - (float(index) + 0.5) / float(closest_phases.size()))
			if distance < closest_phases[index]:
				closest_phases[index] = distance
				posed_landmarks[index * 2] = grip_pose
				posed_landmarks[index * 2 + 1] = head_pose
	var turns := _orbit_turns(lead_samples, Vector3.UP)
	_check(absf(turns - 3.25) < 0.36 and stays_held and animator.current_animation == SHARED_SPIN,
		"Flail heavy %d keeps the head orbiting at the held cadence (%.2f turns)" % [stage, turns])
	_check(continuous_chain, "Flail heavy %d preserves all visible link joins across spin wraps" % stage)
	var grip_travel := grip_min.distance_to(grip_max)
	_check(grip_travel >= 0.10 and haft_travel >= deg_to_rad(14.0),
		"Flail heavy %d visibly drives its orbit with the grip and haft (%.3f m, %.1f°)" % [
			stage, grip_travel, rad_to_deg(haft_travel)])
	var visible_share := float(visible_samples) / float(lead_samples.size())
	var head_width := (head_right - head_left) * 0.5
	_check(visible_share >= 2.0 / 3.0 and head_width >= 1.0 / 3.0,
		"Flail heavy %d keeps the flail head in view during its wide orbit (%.0f%% visible, %.0f%% width)" % [
			stage, visible_share * 100.0, head_width * 100.0])
	return posed_landmarks


func _orbit_turns(samples: PackedVector3Array, expected_axis: Vector3) -> float:
	if samples.size() < 3:
		return 0.0
	var center := Vector3.ZERO
	for sample in samples:
		center += sample
	center /= float(samples.size())
	var normal := Vector3.ZERO
	for index in range(1, samples.size()):
		normal += (samples[index - 1] - center).cross(samples[index] - center)
	if normal.length() < 0.05:
		return 0.0
	normal = normal.normalized()
	if absf(normal.dot(expected_axis)) < 0.75:
		return 0.0
	var angle := 0.0
	var previous := (samples[0] - center).slide(normal).normalized()
	for index in range(1, samples.size()):
		var current := (samples[index] - center).slide(normal).normalized()
		angle += previous.signed_angle_to(current, normal)
		previous = current
	return absf(angle) / TAU


func _check_spin_interruptions(swings: Array[StringName]) -> void:
	var view: Node3D = _player._weapon
	if not view._main_animation.has_animation(&"charge_spin"):
		return
	_reset_pose()
	await _ticks(4)
	swings.clear()
	var heavy_ability: AbilityDefinition = _player._weapon_attack_ability(true)
	_mouse(true)
	for tick in 120:
		await _ticks(1)
		if view._main_animation.current_animation == &"charge_spin" and _player.attack_charge_fraction() >= 0.55:
			break
	var released_before_ready: bool = (view._main_animation.current_animation == &"charge_spin"
		and _player.attack_charge_fraction() < 0.999)
	_mouse(false)
	await _wait_for_swing(swings, 1)
	_check(released_before_ready and swings == [&"light"] and _player._ability_runtime.remaining(heavy_ability) <= 0.00001,
		"Releasing during the orbit before readiness still performs only the light attack")

	for interruption: String in ["Guard", "Equipment change"]:
		_reset_pose()
		await _ticks(4)
		swings.clear()
		_mouse(true)
		await _wait_for_full_charge()
		await _ticks(12)
		var was_spinning: bool = view._main_animation.current_animation == &"charge_spin"
		if interruption == "Guard":
			Input.action_press("block")
		else:
			_player.update_equipment({"main_hand": Items.training_weapon_preview("crypt_knife")})
		await _ticks(4)
		_mouse(false)
		Input.action_release("block")
		await _ticks(18)
		_check(was_spinning and not _player._charging_attack and not _player._strike_pending
			and swings.is_empty() and view._main_animation.current_animation != &"charge_spin",
			"%s interrupts an armed flail spin without releasing a strike" % interruption)


func _check_offhand() -> void:
	_player.update_equipment({"main_hand": Items.training_weapon_preview("crypt_knife"),
		"off_hand": Items.training_weapon_preview(FLAIL)})
	var view: Node3D = _player._weapon
	if not _check(is_instance_valid(view._offhand_flail) and view.has_trace_sockets(true),
			"Paired Penitent Flail resolves its mirrored off-hand chain and trace"):
		return
	var aim: Transform3D = _player.get_aim_transform()
	var points: PackedVector3Array = view.sample_blade(&"dual_light_2", 0.5, aim, true, true, true)
	_check(points.size() == 5 and points[0].is_finite() and points[1].is_finite()
		and points[0].distance_to(points[1]) > 0.12, "Paired strike samples the off-hand flail head")


func _wait_for_full_charge() -> void:
	for tick in 180:
		await _ticks(1)
		if _player.attack_charge_fraction() >= 0.999:
			return


func _wait_for_input() -> void:
	for tick in 180:
		if _player._can_buffer_attack():
			return
		await _ticks(1)


func _wait_for_swing(swings: Array[StringName], count: int) -> bool:
	for tick in 180:
		await _ticks(1)
		if swings.size() >= count:
			return true
	return false


func _mouse(pressed: bool) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = pressed
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func _ticks(count: int) -> void:
	for tick in count:
		await physics_frame
		await process_frame


func _check(condition: bool, description: String) -> bool:
	_checks += 1
	if not condition:
		_failures += 1
		push_error("FAIL " + description)
	return condition
