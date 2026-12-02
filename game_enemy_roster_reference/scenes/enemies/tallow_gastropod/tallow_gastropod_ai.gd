extends "res://shared/combat/enemies/ranged_enemy.gd"

const GroundCast := preload("res://script/combat/ground_cast.gd")
const Wake := preload("res://scenes/enemies/tallow_gastropod/tallow_wake.gd")
const WakeScene := preload("res://scenes/enemies/tallow_gastropod/tallow_wake.tscn")
const WAKE := "tallow_wake"
const REFLUX := "tallow_reflux"
const MIN_WAKE_LENGTH := 0.15
const FLOOR_SAMPLE_STEP := 0.27
const MAX_FLOOR_RISE := 0.23

const DEFINITION := {
	"id": 34,
	"name": "Tallow Gastropod",
	"level": 4,
	"additional_moves_level": 1,
	"family": "tallow_gastropod",
	"weapon": "mandibles",
	"skin": "6f5147",
	"cloth": "9e7952",
	"accent": "d78945",
	"height": 0.93,
	"width": 0.47,
	"scale": 1.0,
	"part": "cursed_ember",
	"ranged": true,
}

var _wake_origin := Vector3.INF
var _recoil_committed := false
var _recoiling := false


func definition() -> Dictionary:
	return DEFINITION


func _is_projectile_attack() -> bool:
	return _move_id == WAKE or super._is_projectile_attack()


func _predict_target() -> Vector3:
	if _move_id == WAKE:
		# The lane is floor-locked, so it has no projectile travel or lead.
		return _player.global_position + Vector3.UP * 1.05
	return super._predict_target()


func _attack_is_ready(move: String) -> bool:
	if move == REFLUX and is_inside_tree() and is_instance_valid(_target):
		var reach := float(_attack_profiles[REFLUX]["start"]) * _attack_scale()
		if _flat(_target.global_position - global_position).length_squared() > reach * reach:
			return false
	return super._attack_is_ready(move)


func select_attack(ready_attacks: Array[String]) -> String:
	return REFLUX if ready_attacks.has(REFLUX) else super.select_attack(ready_attacks)


func _update_tactical_goal(distance: float) -> void:
	if _attack_phase == AttackPhase.READY and not _patterns.is_empty():
		_choose_profile()
	super._update_tactical_goal(distance)


func _begin_attack(direction: Vector3) -> void:
	if _move_id == WAKE:
		var forward := direction if not direction.is_zero_approx() else -global_basis.z
		_wake_origin = GroundCast.floor_point(self, global_position, 0.52)
		_profile = _profile.duplicate()
		var reach := 0.0
		if _wake_origin.is_finite():
			reach = _clear_wake_length(_wake_origin, forward,
				float(_profile["reach"]) * _attack_scale(), float(_profile["width"]) * _attack_scale())
		_profile["reach"] = maxf(MIN_WAKE_LENGTH, reach) / _attack_scale()
	super._begin_attack(direction)
	if _move_id == WAKE and not _wake_origin.is_finite() and is_instance_valid(_attack_warning):
		_attack_warning.hide()


func _floor_warning_origin() -> Vector3:
	if _move_id == WAKE and _wake_origin.is_finite():
		return _wake_origin
	return super._floor_warning_origin()


func _clear_wake_length(origin: Vector3, direction: Vector3, reach: float, width: float) -> float:
	var open_length := GroundCast.open_length(self, origin, direction, reach, width)
	var lateral := direction.cross(Vector3.UP) * width
	var count := maxi(1, ceili(open_length / FLOOR_SAMPLE_STEP))
	var previous := 0.0
	for index in range(1, count + 1):
		var distance := open_length * float(index) / float(count)
		var sample := origin + direction * distance
		for offset: Vector3 in [-lateral, Vector3.ZERO, lateral]:
			var floor := GroundCast.floor_point(self, sample + offset, 0.5)
			if not floor.is_finite() or absf(floor.y - origin.y) > MAX_FLOOR_RISE:
				return previous
		previous = distance
	return open_length


func _release_attack() -> bool:
	if _move_id != WAKE:
		return super._release_attack()
	var ability := _cast_definition()
	if ability == null or not _commit_attack_cost(ability):
		return false
	var reach := 0.0
	var width := float(_warning_footprint["width"])
	if _wake_origin.is_finite():
		reach = _clear_wake_length(_wake_origin, _windup_toward, float(_warning_footprint["reach"]), width)
	if is_instance_valid(_attack_warning):
		_attack_warning.hide()
	if reach <= MIN_WAKE_LENGTH:
		_finish_attack_cast(&"cast_cancel", "No clear floor for the wax")
		return false
	_strike_time = 0.0
	_finish_attack_cast(&"cast_end")
	var wake := WakeScene.instantiate() as Wake
	get_parent().add_child(wake)
	wake.ignite(self, _player, _wake_origin, _windup_toward, reach, width, _attack_damage(),
		_profile, _attack_ability, _ability_trace)
	return true


func _commit_attack_cost(ability: AbilityDefinition) -> bool:
	var committed := super._commit_attack_cost(ability)
	if committed and String(ability.id) == REFLUX:
		_recoil_committed = true
	return committed


func _start_recovery() -> void:
	if _recoil_committed:
		apply_impulse(-_windup_toward, float(_profile["recoil_speed"]))
		_recoil_committed = false
		_recoiling = true
	super._start_recovery()


func _steer_locomotion(to_player: Vector3, delta: float) -> Vector3:
	if _recoiling:
		_recoiling = _impulse.length_squared() > 0.01
		if _recoiling:
			# Recovery pathing would pull the gastropod back into the bite.
			return Vector3.ZERO
	return super._steer_locomotion(to_player, delta)


func _reset_attack() -> void:
	_recoil_committed = false
	_recoiling = false
	_wake_origin = Vector3.INF
	super._reset_attack()
