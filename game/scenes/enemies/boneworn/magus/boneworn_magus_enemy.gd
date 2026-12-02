extends "res://shared/combat/enemies/ranged_enemy.gd"
## Ranged staff caster with an authored eight-direction walk set.

const BoltBinding := preload("res://scenes/enemies/boneworn/magus/necrotic_bolt_binding.gd")

const WALK_CLIPS: Array[StringName] = [
	&"Walk", &"Walk_ForwardLeft", &"Walk_Left", &"Walk_BackLeft",
	&"Walk_Back", &"Walk_BackRight", &"Walk_Right", &"Walk_ForwardRight",
]
# Auto-Rig Pro exports these upper-body branches as separate deform roots.
const HIT_UPPER_ROOTS: Array[StringName] = [
	&"spine_01.x", &"spine_02.x", &"head.x",
	&"arm_stretch.l", &"arm_stretch.r", &"forearm_stretch.l", &"forearm_stretch.r",
	&"hand.l", &"hand.r",
]
# Authored travel over one complete walk cycle, in WALK_CLIPS order.
const STRIDE_METRES := [0.814080, 0.632749, 0.508440, 0.559633, 0.541690, 0.559633, 0.508440, 0.632749]
const LATERAL_PACE := 1.13
const SECTOR := TAU / 8.0
const STAGGER := &"Stagger"
# The glTF importer consumes the Blender action's _Loop suffix.
const STUNNED_LOOP := &"Stunned"
const STUN_RECOVERY_BLEND := 0.16
const DRAIN_EXIT_BLEND := 0.18
const CLOSE_BOLT_SNAP_RANGE := 2.85
const REPOSITION_STEP := 1.30
const BLOCKED_RELEASE_RECHECK := 0.65

enum LifeDrainPose { NONE, WINDUP, CHANNEL }
enum Footwork { HOLD, STRAFE, REPOSITION }

@export_group("Combat Footwork")
## Lower end of the randomized footwork window after a cast. A hold uses a shorter share of this time.
@export_range(0.0, 6.0, 0.05, "or_greater", "suffix:s") var minimum_reposition_seconds := 1.70
## Upper end of the randomized footwork window. Values below the minimum use the minimum duration.
@export_range(0.0, 6.0, 0.05, "or_greater", "suffix:s") var maximum_reposition_seconds := 2.35

var _active_bolt: BoltBinding
var _life_drain_pose := LifeDrainPose.NONE
var _life_drain_windup_clip: Animation
var _life_drain_exit_pending := false
var _bolt_release_tick := -1
var _previous_animation_process := AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_IDLE
var _previous_modifier_process := Skeleton3D.MODIFIER_CALLBACK_MODE_PROCESS_IDLE
var _staff_hand := -1
var _muzzle_in_hand := Transform3D.IDENTITY
var _release_muzzles: Dictionary[String, Vector3] = {}
var _beam_release_origins: Dictionary[String, Vector3] = {}
var _bolt_ray := PhysicsRayQueryParameters3D.new()
var _selected_move := ""
var _last_cast := ""
var _previous_cast := ""
var _footwork := Footwork.HOLD
var _footwork_until := 0.0
var _strafe_side := 1.0
var _reposition_goal := Vector3.INF
var _blocked_release_move := ""
var _blocked_release_position := Vector3.INF
var _blocked_release_aim := Vector3.INF
var _blocked_release_until := 0.0

@onready var _animation: AnimationPlayer = $Model/Visual/AnimationPlayer
@onready var _skeleton: Skeleton3D = $"Model/Visual/char_grp/Boneworn Magus Rig/Skeleton3D"


func definition() -> Dictionary:
	return {"id": 57, "name": "Boneworn Magus", "family": "Boneworn", "height": 1.8,
		"level": 1, "additional_moves_level": 1, "part": "", "proper_name": true,
		"ranged": true, "spawn_in_pool": false}


func _ready() -> void:
	super()
	_model.bind_hit_reactions(_animation, _skeleton, HIT_UPPER_ROOTS)
	var staff_socket := _skeleton.find_child("Socket_NecroStaff", true, false) as Node3D
	var attachment := staff_socket.get_parent() as BoneAttachment3D if staff_socket != null else null
	var muzzle := staff_socket.find_child("NecroticBoltOrigin", true, false) as Node3D if staff_socket != null else null
	if attachment != null and muzzle != null:
		_staff_hand = _skeleton.find_bone(attachment.bone_name)
		_muzzle_in_hand = attachment.global_transform.affine_inverse() * muzzle.global_transform
	_sample_cast_origins()
	_bolt_ray.hit_from_inside = true
	for clip: StringName in WALK_CLIPS + [&"Idle"]:
		_animation.get_animation(clip).loop_mode = Animation.LOOP_LINEAR
	if _animation.has_animation(STAGGER):
		_animation.get_animation(STAGGER).loop_mode = Animation.LOOP_NONE
	if _animation.has_animation(STUNNED_LOOP):
		_animation.get_animation(STUNNED_LOOP).loop_mode = Animation.LOOP_LINEAR
	_animation.animation_finished.connect(_on_animation_finished)
	_animation.play(&"Idle")
	died.connect(_pause_pose)
	if is_instance_valid(_player):
		var towards := _flat(_player.global_position - global_position)
		if not towards.is_zero_approx():
			global_rotation.y = atan2(-towards.x, -towards.z)


func _physics_process(delta: float) -> void:
	super(delta)
	if _dead or not _stun_intro_event.is_empty():
		return
	if _active_bolt != null:
		if _bolt_release_tick >= 0 and Engine.get_physics_frames() > _bolt_release_tick:
			if _animation.is_playing():
				_animation.advance(delta * _attack_speed_factor())
			else:
				_finish_bolt_motion()
		if _active_bolt != null:
			return
	if _life_drain_pose != LifeDrainPose.NONE:
		return
	var was_playing_stun := _animation.current_animation == STUNNED_LOOP
	if was_playing_stun and is_stunned():
		return
	var locomotion_blend := STUN_RECOVERY_BLEND if was_playing_stun else 0.10
	if _life_drain_exit_pending:
		locomotion_blend = DRAIN_EXIT_BLEND
		_life_drain_exit_pending = false
	var planar := _flat(get_real_velocity())
	if planar.length_squared() < 0.0025:
		if _animation.current_animation != "Idle":
			_animation.play(&"Idle", locomotion_blend)
		_animation.speed_scale = 1.0
		return
	var sector := _locomotion_sector(planar)
	var clip := WALK_CLIPS[sector]
	var length := _animation.get_animation(clip).length
	if _animation.current_animation != clip:
		var phase := 0.0
		if StringName(_animation.current_animation) in WALK_CLIPS:
			phase = _animation.current_animation_position / _animation.current_animation_length
		_animation.play(clip, locomotion_blend)
		_animation.seek(phase * length)
	_animation.speed_scale = planar.length() * length / (STRIDE_METRES[sector] * _size_multiplier)


func _admit_attack() -> bool:
	return _active_bolt == null and super()


func _can_commit_here() -> bool:
	return _selected_move == _move_id and _combat_time >= _footwork_until and super()


func _sample_cast_origins() -> void:
	for ability in ability_loadout:
		var binding := _ability_animation_binding(ability)
		if binding == null:
			continue
		var bolt := binding as BoltBinding
		var samples_beam := ability.delivery_kind() == AbilityDelivery.Kind.TARGET_BEAM
		var clip := binding.windup_clip if samples_beam else binding.release_clip
		if (not samples_beam and (bolt == null or _staff_hand < 0)) or not _animation.has_animation(clip):
			continue
		_animation.play(clip)
		_animation.advance(0.0)
		var clip_time := _animation.current_animation_length if samples_beam else bolt.release_time
		_animation.seek(clampf(clip_time, 0.0, _animation.current_animation_length), true, true)
		var local_origin := to_local(_ability_cue_origin(ability))
		if samples_beam:
			_beam_release_origins[String(ability.id)] = local_origin
		else:
			_release_muzzles[String(ability.id)] = local_origin
		_animation.stop()


func _update_tactical_goal(distance: float) -> void:
	if not _sight or not is_instance_valid(_target):
		_selected_move = ""
		_reposition_goal = Vector3.INF
		super(distance)
		return
	var aim := _projectile_target_position()
	var taking_footwork := _combat_time < _footwork_until
	if not taking_footwork and _attack_phase == AttackPhase.READY and _active_bolt == null and not is_stunned():
		_choose_tactical_cast(distance, aim)
	super(distance)
	# Keep the coordinator's approach when range, retreat or its firing lane has priority.
	if not _shooting_lane:
		return
	var needs_clear_lane := not _cast_path_clear(_move_id, aim)
	_shooting_lane = not needs_clear_lane
	if not needs_clear_lane and not taking_footwork:
		_reposition_goal = Vector3.INF
		return
	if not needs_clear_lane:
		_has_move_goal = false
		if _footwork == Footwork.HOLD or _is_close_bolt(global_position):
			return
	elif _reposition_goal.is_finite() and not _cast_path_clear(_move_id, aim, _reposition_goal):
		_reposition_goal = Vector3.INF
	if not _reposition_goal.is_finite():
		_reposition_goal = _find_cast_reposition(aim, needs_clear_lane)
	if _reposition_goal.is_finite():
		_set_move_goal(_reposition_goal)


func _choose_tactical_cast(distance: float, aim: Vector3) -> void:
	# Keep the last decision while it remains legal. Timing out an encounter's attack meter
	# or receiving another movement update must not make the Magus roll again.
	if _selected_move.is_empty() or not _can_plan_cast(_selected_move, distance, aim):
		_selected_move = ""
		var best_score := -INF
		for move: String in _patterns:
			if not _can_plan_cast(move, distance, aim):
				continue
			var score := _cast_score(move, distance)
			if score > best_score:
				best_score = score
				_selected_move = move
	if not _selected_move.is_empty():
		_move_id = _selected_move
		_profile = _attack_profiles[_move_id]


func _can_plan_cast(move: String, distance: float, aim: Vector3) -> bool:
	return (_attack_is_ready(move) and distance <= float(_attack_profiles[move]["start"])
		and _cast_path_clear(move, aim))


func _cast_score(move: String, distance: float) -> float:
	var score := 1.22
	var grounded_pressure := distance < CLOSE_BOLT_SNAP_RANGE
	match _attack_profiles[move].get("shape", ""):
		"ray":
			if float(_attack_profiles[move].get("projectile_gravity", 0.0)) > 0.0:
				score = 0.72 if grounded_pressure else 1.05
			elif grounded_pressure:
				score += 0.55
			elif _last_cast.is_empty():
				score += 0.22
		"beam":
			score = 0.52 if grounded_pressure else 1.04
			if _last_cast.is_empty():
				score -= 0.26
	if move == _last_cast:
		score -= 0.65
	if move == _previous_cast:
		score -= 0.35
	return score + _attack_rng.randf_range(0.0, 0.24)


func _cast_path_clear(move: String, aim: Vector3, from_position := Vector3.INF) -> bool:
	var shooter := from_position if from_position.is_finite() else global_position
	if _release_muzzles.has(move):
		if (move == _blocked_release_move and _combat_time < _blocked_release_until
				and _blocked_release_position.distance_squared_to(shooter) < 0.16
				and _blocked_release_aim.distance_squared_to(aim) < 0.25):
			return false
		return _projected_bolt_line_clear(shooter, aim, move)
	var ability: AbilityDefinition = _abilities_by_id.get(move)
	if ability == null:
		return false
	if ability.delivery_kind() == AbilityDelivery.Kind.TARGET_BEAM:
		var origin := _projected_cast_origin(shooter, aim, _beam_release_origins.get(move, Vector3.INF))
		if not origin.is_finite():
			origin = _ability_cue_origin(ability) + shooter - global_position
		var beam_aim := _target_beam_aim_point(origin)
		return (origin.distance_squared_to(beam_aim) <= float(_attack_profiles[move]["reach"]) ** 2
			and _world_line_clear(Vector3(shooter.x, origin.y, shooter.z), origin)
			and _world_line_clear(origin, beam_aim))
	return true


func _find_cast_reposition(aim: Vector3, require_clear_lane: bool) -> Vector3:
	var away := _flat(global_position - _target.global_position).normalized()
	if away.is_zero_approx():
		away = global_basis.z
	var side := away.cross(Vector3.UP) * _strafe_side
	var choices := [side, -side]
	if require_clear_lane:
		choices.append(away)
	elif _footwork == Footwork.REPOSITION:
		choices = [away, side, -side]
	for step: float in [REPOSITION_STEP, REPOSITION_STEP * 1.85]:
		for direction: Vector3 in choices:
			var candidate := global_position + direction * step
			var route: PackedVector3Array = _route.call(global_position, candidate) if _route.is_valid() else PackedVector3Array()
			if route.is_empty() or route[-1].distance_squared_to(candidate) > 0.16:
				continue
			if require_clear_lane and not _cast_path_clear(_move_id, aim, route[-1]):
				continue
			return route[-1]
	return Vector3.INF


func _projected_bolt_line_clear(from_position: Vector3, aim: Vector3, move := "") -> bool:
	var move_id := _move_id if move.is_empty() else move
	var origin := _projected_cast_origin(from_position, aim, _release_muzzles.get(move_id, Vector3.INF))
	return origin.is_finite() and _bolt_line_clear(from_position, origin, aim, _attack_profiles[move_id])


func _projected_cast_origin(from_position: Vector3, aim: Vector3, local_origin: Vector3) -> Vector3:
	var facing := _flat(aim - from_position).normalized()
	if not local_origin.is_finite() or facing.is_zero_approx():
		return Vector3.INF
	return from_position + Basis.looking_at(facing, Vector3.UP) * (local_origin * global_basis.get_scale())


func _bolt_line_clear(shooter: Vector3, origin: Vector3, aim: Vector3, profile: Dictionary) -> bool:
	var space := get_world_3d().direct_space_state
	# The animated staff can extend through a thin wall. Check that the release
	# position is reachable from the caster before sweeping toward the target.
	if not _world_line_clear(Vector3(shooter.x, origin.y, shooter.z), origin):
		return false
	var close := _is_close_bolt(shooter)
	if origin.is_equal_approx(aim):
		return close
	var speed := float(profile["speed"]) * _projectile_speed_multiplier
	var gravity := float(profile.get("projectile_gravity", 0.0))
	var velocity := _projectile_launch_velocity(origin, aim, speed, gravity)
	if velocity.is_zero_approx():
		return false
	var points := _projectile_path_points(origin, velocity, gravity, aim)
	if points.size() < 2:
		return false
	_bolt_ray.collision_mask = WORLD_LAYER | PLAYER_LAYER
	for index in range(1, points.size()):
		_bolt_ray.from = points[index - 1]
		_bolt_ray.to = points[index]
		var hit := space.intersect_ray(_bolt_ray)
		if not hit.is_empty():
			return hit.get("collider") == _player
	return not close


func _world_line_clear(from: Vector3, to: Vector3) -> bool:
	if from.is_equal_approx(to):
		return true
	_bolt_ray.collision_mask = WORLD_LAYER
	_bolt_ray.from = from
	_bolt_ray.to = to
	return get_world_3d().direct_space_state.intersect_ray(_bolt_ray).is_empty()


func _is_close_bolt(shooter: Vector3) -> bool:
	return _flat(_player.global_position - shooter).length_squared() < CLOSE_BOLT_SNAP_RANGE ** 2


func _begin_attack(direction: Vector3) -> void:
	_selected_move = ""
	var ability := _cast_definition()
	var binding := _ability_animation_binding(ability)
	if binding is BoltBinding and _animation.has_animation(binding.release_clip):
		_active_bolt = binding
		_bolt_release_tick = -1
		_previous_animation_process = _animation.callback_mode_process
		_animation.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
		_previous_modifier_process = _skeleton.modifier_callback_mode_process
		_skeleton.modifier_callback_mode_process = Skeleton3D.MODIFIER_CALLBACK_MODE_PROCESS_PHYSICS
		_animation.get_animation(binding.release_clip).loop_mode = Animation.LOOP_NONE
		_animation.speed_scale = 1.0
		_animation.play(binding.release_clip, 0.08)
		_animation.advance(0.0)
	elif ability != null and ability.delivery_kind() == AbilityDelivery.Kind.TARGET_BEAM:
		_begin_life_drain_windup(binding)
	super(direction)


func _advance_windup(delta: float, to_player: Vector3) -> float:
	var progress := super(delta, to_player)
	if _active_bolt != null and progress < 1.0:
		_advance_bolt_pose(_bolt_release_time() * progress)
		if is_instance_valid(_windup_presentation):
			_windup_presentation.global_position = _ability_cue_origin(_active_bolt.ability)
	elif _life_drain_pose == LifeDrainPose.WINDUP:
		_sample_life_drain_windup(progress)
	return progress


func _release_attack() -> bool:
	if _life_drain_pose == LifeDrainPose.WINDUP:
		_sample_life_drain_windup(1.0)
	if _active_bolt != null:
		_bolt_release_tick = Engine.get_physics_frames()
		_advance_bolt_pose(_bolt_release_time())
		var target := _projectile_target_position()
		var origin := _ability_cue_origin(_active_bolt.ability)
		_aim_position = target if _is_close_bolt(global_position) else _lead_projectile_target(target, origin, 0.0)
		if not _bolt_line_clear(global_position, origin, _aim_position, _profile):
			if _aim_position.is_equal_approx(target) or not _bolt_line_clear(global_position, origin, target, _profile):
				_blocked_release_move = _move_id
				_blocked_release_position = global_position
				_blocked_release_aim = target
				_blocked_release_until = _combat_time + BLOCKED_RELEASE_RECHECK
				_reposition_goal = Vector3.INF
				_decision_time = 0.0
				_finish_attack_cast(&"cast_cancel", "No clear line from the staff")
				_finish_bolt_motion()
				return false
			_aim_position = target
	var committed := super()
	if not committed:
		_finish_bolt_motion()
		_finish_life_drain_motion()
	elif _attack_phase == AttackPhase.CHANNEL and _is_target_beam():
		_remember_cast()
	return committed


func _begin_life_drain_windup(binding: EnemyAbilityBinding) -> void:
	_life_drain_pose = LifeDrainPose.WINDUP
	_previous_animation_process = _animation.callback_mode_process
	_animation.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	if binding == null or not _animation.has_animation(binding.windup_clip):
		return
	_life_drain_windup_clip = _animation.get_animation(binding.windup_clip)
	_life_drain_windup_clip.loop_mode = Animation.LOOP_NONE
	_animation.speed_scale = 1.0
	_animation.play(binding.windup_clip, 0.08)
	_animation.advance(0.0)


func _sample_life_drain_windup(progress: float) -> void:
	if _life_drain_windup_clip != null and _animation.is_playing():
		var clip_time := _life_drain_windup_clip.length * progress
		_animation.advance(maxf(0.0, clip_time - _animation.current_animation_position))
	if is_instance_valid(_windup_presentation):
		_windup_presentation.global_position = _ability_cue_origin(_cast_definition())


func _on_target_beam_started(ability: AbilityDefinition) -> void:
	_life_drain_pose = LifeDrainPose.CHANNEL
	_life_drain_windup_clip = null
	_animation.callback_mode_process = _previous_animation_process
	var binding := _ability_animation_binding(ability)
	if binding != null and _animation.has_animation(binding.channel_clip):
		_animation.get_animation(binding.channel_clip).loop_mode = Animation.LOOP_LINEAR
		_animation.speed_scale = 1.0
		_animation.play(binding.channel_clip, 0.10)
		_animation.advance(0.0)


func _on_target_beam_ended() -> void:
	_finish_life_drain_motion()


func _finish_life_drain_motion() -> void:
	if _life_drain_pose == LifeDrainPose.NONE:
		return
	_animation.callback_mode_process = _previous_animation_process
	_life_drain_pose = LifeDrainPose.NONE
	_life_drain_windup_clip = null
	_life_drain_exit_pending = true


func _fire_volley() -> void:
	super()
	if _active_bolt != null:
		_remember_cast()
		_begin_footwork()


func _finish_target_beam(kind: StringName, detail := "") -> void:
	super(kind, detail)
	if kind == &"cast_end" and is_instance_valid(_target):
		_begin_footwork(0.75)


func _remember_cast() -> void:
	_previous_cast = _last_cast
	_last_cast = _move_id


func _begin_footwork(duration_scale := 1.0) -> void:
	var seconds := _attack_rng.randf_range(minimum_reposition_seconds,
		maxf(minimum_reposition_seconds, maximum_reposition_seconds))
	if _is_close_bolt(global_position):
		_footwork = Footwork.HOLD
	else:
		# A fresh open lane favors variety between casts. Keep this choice through the window.
		_footwork = ((_footwork + _attack_rng.randi_range(1, 2)) % Footwork.size()) as Footwork
		_strafe_side = -1.0 if _attack_rng.randf() < 0.5 else 1.0
	if _footwork == Footwork.HOLD:
		seconds *= 0.55
	_footwork_until = _combat_time + seconds * duration_scale
	_reposition_goal = Vector3.INF
	_blocked_release_move = ""


func _bolt_release_time() -> float:
	return clampf(_active_bolt.release_time, 0.0, _animation.current_animation_length)


func _advance_bolt_pose(seconds: float) -> void:
	# Advance the visual to the shared cast clock. The release step evaluates this pose before cues and flight.
	_animation.advance(maxf(0.0, seconds - _animation.current_animation_position))


func _ability_cue_origin(ability: AbilityDefinition) -> Vector3:
	var binding := _ability_animation_binding(ability)
	if _staff_hand >= 0 and binding is BoltBinding and binding.cast_bone == &"bolt_origin":
		var delta := get_physics_process_delta_time() if _active_bolt != null else 0.0
		var hand := _model.sample_bone_global_pose(_skeleton, _staff_hand, delta)
		return _skeleton.to_global((hand * _muzzle_in_hand).origin)
	return super(ability)


func _reset_attack() -> void:
	if _bolt_release_tick < 0 or _dead or is_stunned():
		_finish_bolt_motion()
	super()
	_finish_life_drain_motion()


func _finish_bolt_motion() -> void:
	if _active_bolt != null:
		_active_bolt = null
		_bolt_release_tick = -1
		_animation.callback_mode_process = _previous_animation_process
		_skeleton.modifier_callback_mode_process = _previous_modifier_process


func _play_stun_intro() -> bool:
	if _dead or not _animation.has_animation(STAGGER) or _animation.get_animation(STAGGER).length <= 0.0:
		return false
	_finish_bolt_motion()
	_finish_life_drain_motion()
	_animation.speed_scale = 1.0
	_animation.play(STAGGER, 0.08)
	return true


func _on_animation_finished(clip: StringName) -> void:
	if _dead:
		return
	if clip == STAGGER and not _stun_intro_event.is_empty():
		if _animation.has_animation(STUNNED_LOOP):
			# The loop opens on Stagger's last pose. Evaluate it at the handoff so the next tick moves the loop forward.
			_animation.play(STUNNED_LOOP, 0.0)
			_animation.advance(0.0)
		else:
			_animation.play(&"Idle", 0.08)
		_finish_stun_intro()
	elif _active_bolt != null and clip == _active_bolt.release_clip and Engine.get_physics_frames() != _bolt_release_tick:
		_finish_bolt_motion()


func _steer_locomotion(to_player: Vector3, delta: float) -> Vector3:
	if _active_bolt != null:
		return Vector3.ZERO
	var locomotion := super(to_player, delta)
	if not strafe_while_targeting or not _engaged or not is_instance_valid(_target):
		return locomotion
	var sector := _locomotion_sector(locomotion)
	var clip := WALK_CLIPS[sector]
	var pace := LATERAL_PACE if clip == &"Walk_Left" or clip == &"Walk_Right" else 1.0
	return locomotion * (pace * STRIDE_METRES[sector] / STRIDE_METRES[0])


func _locomotion_sector(planar: Vector3) -> int:
	var bearing := atan2(-global_basis.x.dot(planar), -global_basis.z.dot(planar))
	return posmod(roundi(bearing / SECTOR), WALK_CLIPS.size())


func _pause_pose(_actor: CharacterBody3D) -> void:
	_animation.pause()
	_keep_staff_in_ragdoll_grip()
	var eyes := _skeleton.get_node_or_null("EyeSocketAttachment") as BoneAttachment3D
	if eyes != null:
		eyes.hide()


func _keep_staff_in_ragdoll_grip() -> void:
	var mount := _skeleton.find_bone(&"staff_carry")
	var left := _skeleton.find_bone(&"hand.l")
	var right := _skeleton.find_bone(&"hand.r")
	if mount < 0 or left < 0 or right < 0:
		return
	_skeleton.force_update_all_bone_transforms()
	var mounted_pose := _skeleton.get_bone_global_pose(mount)
	var left_pose := _skeleton.get_bone_global_pose(left)
	var right_pose := _skeleton.get_bone_global_pose(right)
	if mounted_pose.origin.distance_squared_to(right_pose.origin) >= mounted_pose.origin.distance_squared_to(left_pose.origin):
		return
	# The channel moves the mount to the right grip. Keep its final world pose
	# when the ragdoll takes over and drives that hand independently.
	var mount_in_hand := right_pose.affine_inverse() * mounted_pose
	_skeleton.set_bone_parent(mount, right)
	_skeleton.set_bone_pose(mount, mount_in_hand)
