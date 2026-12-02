extends "res://shared/combat/enemies/enemy.gd"

const DESCENDING := "ossuary_descending_cut"
const BACKHAND := "ossuary_backhand_cut"
const SHIELD_GUARD := "ossuary_shield_guard"
const GUARD_ON := &"Block On"
const GUARD_OFF := &"Block Off"

const DEFINITION := {
	"id": 1,
	"name": "Ossuary Sentinel",
	"level": 1,
	"additional_moves_level": 1,
	"family": "skeleton",
	"weapon": "shield_sword",
	"skin": "a3967c",
	"cloth": "573c34",
	"accent": "896952",
	"height": 1.74,
	"width": 0.33,
	"scale": 1.0,
	"part": "bone_shard",
}

var _shield_elapsed := -1.0
var _shield_length := 0.0
var _shield_on := 0.0
var _shield_off := 0.0
var _shield_cosine := 1.0
var _guarded_since_attack := false

var _chaining := false


func definition() -> Dictionary:
	return DEFINITION


func select_attack(ready_attacks: Array[String]) -> String:
	return DESCENDING if DESCENDING in ready_attacks else super.select_attack(ready_attacks)


func is_shield_blocking() -> bool:
	return not _dead and _shield_elapsed >= _shield_on and _shield_elapsed < _shield_off


func _physics_process(delta: float) -> void:
	if _shield_elapsed >= 0.0:
		_shield_elapsed += delta
		if _shield_elapsed >= _shield_length:
			_close_shield_window(&"cast_end", "Shield lowered")
	super._physics_process(delta)


func _publish_brain_facts(distance: float) -> void:
	super._publish_brain_facts(distance)
	if _shield_elapsed < 0.0 and not _guarded_since_attack and _brain.get_value(&"combat_awake", false) \
			and not is_stunned() and _attack_phase == AttackPhase.READY and _recovery <= 0.0 and _sight:
		_try_raise_shield(distance)
	if _shield_elapsed >= 0.0:
		_windup_pose = clampf(_shield_elapsed / _shield_length, 0.0, 1.0)
		_set_brain_flag(&"attack_ready", false)
		_set_brain_flag(&"has_move_goal", false)


func _try_raise_shield(distance: float) -> void:
	var ability := _abilities_by_id.get(SHIELD_GUARD) as AbilityDefinition
	if not _ability_runtime.can_start(ability, mana) or not _encounter.owns_melee_slot(self, _target):
		return
	var guard_profile := ability.runtime_profile()
	var guard_range := float(guard_profile.get("guard_range", 0.0)) * _attack_scale()
	if distance > guard_range:
		return
	_model.select_attack_animation(StringName(SHIELD_GUARD), _ability_animation_binding(ability))
	var clip := _model.strike_clip()
	if clip == null or not clip.has_marker(GUARD_ON) or not clip.has_marker(GUARD_OFF):
		return
	var on_time := clip.get_marker_time(GUARD_ON)
	var off_time := clip.get_marker_time(GUARD_OFF)
	if on_time < 0.0 or off_time <= on_time or off_time > clip.length \
			or not _ability_runtime.try_commit(ability, mana, _spend_mana):
		return
	_shield_on = on_time
	_shield_off = off_time
	_shield_length = clip.length
	_shield_cosine = cos(deg_to_rad(clampf(float(guard_profile.get("guard_half_angle", 0.0)), 0.0, 90.0)))
	_shield_elapsed = 0.0
	_guarded_since_attack = true
	velocity.x *= 0.20
	velocity.z *= 0.20
	_emit_cast(&"cast_start", _combat_ability(SHIELD_GUARD), "", "Raises shield")


func _steer_locomotion(to_player: Vector3, delta: float) -> Vector3:
	if _shield_elapsed >= 0.0:
		if _sight:
			_turn(to_player, delta * 0.40)
		return Vector3.ZERO
	return super._steer_locomotion(to_player, delta)


func _close_shield_window(kind: StringName, detail: String) -> void:
	if _shield_elapsed < 0.0:
		return
	_shield_elapsed = -1.0
	_emit_cast(kind, _combat_ability(SHIELD_GUARD), "", detail)


func take_hit(damage_by_type: Dictionary, source: Node3D, hit_point := Vector3.INF,
		impact_direction := Vector3.ZERO, weapon_contact: Dictionary = {}) -> Dictionary:
	var direction := Vector3.ZERO
	if is_shield_blocking() and float(damage_by_type.get("physical", 0.0)) > 0.0:
		if is_instance_valid(source) and source.is_inside_tree():
			direction = _flat(source.global_position - global_position).normalized()
		if direction.is_zero_approx():
			direction = -_flat(impact_direction).normalized()
	var forward := _flat(-global_basis.z).normalized()
	if direction.is_zero_approx() or forward.dot(direction) < _shield_cosine:
		return super.take_hit(damage_by_type, source, hit_point, impact_direction, weapon_contact)

	var remaining_damage := damage_by_type.duplicate()
	remaining_damage.erase("physical")
	_notice_hit(source)
	var contact := hit_point if hit_point.is_finite() else aim_point()
	CombatImpact.world(self, contact, direction, &"metal")
	CombatFloaters.outcome(get_parent() as Node3D, contact, "Blocked")
	_emit_cast(&"status", _combat_ability(SHIELD_GUARD), "", "Blocked frontal Physical damage")
	return super.take_hit(remaining_damage, source, hit_point, impact_direction, weapon_contact)


func _present_stun(duration: float, source: Node, ability: Dictionary) -> bool:
	var applied := super._present_stun(duration, source, ability)
	if applied:
		_close_shield_window(&"cast_cancel", "Stunned")
	return applied


func _die(source: Node3D, direction := Vector3.ZERO, weapon_contact: Dictionary = {},
		overkill := 0.0, body_resistance := 1.0, hit_point := Vector3.INF) -> void:
	_close_shield_window(&"cast_cancel", "Defeated")
	super._die(source, direction, weapon_contact, overkill, body_resistance, hit_point)


func _begin_attack(direction: Vector3) -> void:
	_guarded_since_attack = false
	_chaining = false
	super._begin_attack(direction)
	_swing_steps_in = false


func _drive_attack(command: StringName, context: Dictionary) -> StringName:
	if command != &"stop" and context["phase"] == &"commit" and _chaining and _attack_phase == AttackPhase.WINDUP:
		var delta := float(context["delta"]) * _attack_speed_factor()
		_windup_pose = _advance_windup(delta, _flat(_target.global_position - global_position))
		if _attack_remaining <= 0.0 and not _release_attack():
			return &"failure"
		return &"running"
	return super._drive_attack(command, context)


func _advance_area_trace() -> bool:
	var strike_seconds := _strike_seconds()
	var clip_time := _trace_markers.at_elapsed(_strike_time, strike_seconds)
	if _attack_cast_open and clip_time >= _trace_markers.impact:
		if not _commit_attack_cost(_cast_definition()):
			return true
		_finish_attack_cast(&"cast_end")
		_resolve_area_attack()
	if _strike_time < strike_seconds:
		return false
	return not _try_chain_backhand()


func _area_attack_contains_player() -> bool:
	return absf(_player.global_position.y - _attack_origin.y) <= 0.85 and super._area_attack_contains_player()


func _strike_progress() -> float:
	if _attack_phase == AttackPhase.AREA_TRACE:
		return clampf(_strike_time / _strike_seconds(), 0.0, 1.0)
	return super._strike_progress()


func _strike_seconds() -> float:
	return maxf(0.10, float(_profile.get("strike_seconds", STRIKE_CLIP_SECONDS)))


func _try_chain_backhand() -> bool:
	if _move_id != DESCENDING or _chaining or not _attack_is_ready(BACKHAND) \
			or not is_instance_valid(_target) or not _has_sight():
		return false
	var offset := _flat(_target.global_position - global_position)
	var backhand_profile: Dictionary = _attack_profiles[BACKHAND]
	if offset.length() > float(backhand_profile["start"]) * _attack_scale():
		return false
	_chaining = true
	_move_id = BACKHAND
	_profile = backhand_profile
	_strike_time = -1.0
	_windup_pose = 0.0
	super._begin_attack(offset.normalized())
	_swing_steps_in = false
	return true


func _reset_attack() -> void:
	_chaining = false
	super._reset_attack()
