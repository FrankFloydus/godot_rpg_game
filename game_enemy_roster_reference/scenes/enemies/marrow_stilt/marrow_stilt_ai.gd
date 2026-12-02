extends "res://shared/combat/enemies/enemy.gd"

const GroundCast := preload("res://script/combat/ground_cast.gd")
const StiltImpact := preload("res://shared/combat/effects/combat_impact.gd")
const PROCESSION := "marrow_stilt_procession"
const STEP_COUNT := 3
const MAX_FLOOR_CHANGE := 0.26
const MAX_FOOT_TRANSITION_REACH := 1.83

const DEFINITION := {
	"id": 33,
	"name": "Marrow Stilt",
	"level": 4,
	"family": "marrow_stilt",
	"weapon": "legs",
	"skin": "615d52",
	"cloth": "34302c",
	"accent": "ac8b6a",
	"height": 1.71,
	"width": 0.43,
	"scale": 1.0,
	"part": "bone_shard",
	"additional_moves_level": 1,
}

var _footfalls := PackedVector3Array()
var _footfall_phases := PackedFloat32Array()
var _footfall_marks: Array[MeshInstance3D] = []
var _footfall_profile: Dictionary
var _next_footfall := 0
var _procession_elapsed := 0.0
var _procession_duration := 1.0


func definition() -> Dictionary:
	return DEFINITION


func _show_ground_warning(profile: Dictionary, origin: Vector3,
		direction := Vector3.FORWARD) -> void:
	if _move_id != PROCESSION:
		super._show_ground_warning(profile, origin, direction)
		return

	_clear_footfalls()
	var scale_factor := _attack_scale()
	_footfall_profile = {"shape": "disc", "reach": float(_profile["footfall_radius"]) * scale_factor}
	var side := direction.cross(Vector3.UP)
	for index in STEP_COUNT:
		var distance := (float(_profile["first_footfall"]) + float(index) * float(_profile["step_spacing"])) * scale_factor
		var lateral := (-1.0 if index % 2 == 0 else 1.0) * float(_profile["footfall_lateral"]) * scale_factor
		var toward := direction * distance + side * lateral
		if toward.length() > float(profile["reach"]):
			break
		var horizontal_target := origin + toward
		var floor := GroundCast.floor_point(self, horizontal_target, 0.70)
		if not floor.is_finite() or absf(floor.y - origin.y) > MAX_FLOOR_CHANGE:
			break
		var width := float(_footfall_profile["reach"]) * 0.75
		if GroundCast.open_length(self, origin, toward.normalized(), toward.length() + 0.08, width) < toward.length():
			break
		_footfalls.append(floor)
		if index >= _footfall_marks.size():
			var mark := Telegraph.make_node()
			add_child(mark)
			_footfall_marks.append(mark)
		Telegraph.present(_footfall_marks[index], _footfall_profile, floor)


func _begin_attack(direction: Vector3) -> void:
	super._begin_attack(direction)
	if _move_id != PROCESSION:
		return

	_procession_duration = maxf(0.1, float(_profile["procession_time"]))
	var clip := _model.strike_clip()
	for index in STEP_COUNT:
		var marker := StringName("Footfall %d" % (index + 1))
		var phase := (0.18 + float(index) * 0.255)
		if clip != null and clip.length > 0.0 and clip.has_marker(marker):
			phase = clip.get_marker_time(marker) / clip.length
		_footfall_phases.append(clampf(phase, 0.03, 0.96) * _procession_duration)
	var margin := float(_footfall_profile["reach"])
	_windup_total = TelegraphRules.warning_seconds(_windup_total, margin, _player)
	_attack_remaining = _windup_total


func _advance_windup(delta: float, to_player: Vector3) -> float:
	var progress := super._advance_windup(delta, to_player)
	if _move_id == PROCESSION:
		_update_footfall_marks()
	return progress


func _release_attack() -> bool:
	if _move_id == PROCESSION and _footfalls.is_empty():
		_finish_attack_cast(&"cast_cancel", "No clear foothold")
		return false
	return super._release_attack()


func _advance_dash(delta: float) -> bool:
	if _move_id != PROCESSION:
		return super._advance_dash(delta)

	_procession_elapsed = minf(_procession_elapsed + delta, _procession_duration)
	while _next_footfall < _footfalls.size():
		var contact_time := _footfall_phases[_next_footfall]
		var step_start := 0.0 if _next_footfall == 0 else _footfall_phases[_next_footfall - 1]
		var advance_per_step := float(_profile["advance_per_step"]) * _attack_scale()
		var travel := (float(_next_footfall) + smoothstep(step_start, contact_time, _procession_elapsed)) * advance_per_step
		if not _advance_procession(maxf(0.0, travel - _dash_travel)):
			_finish_attack_cast(&"cast_cancel", "Path obstructed")
			_clear_footfalls()
			return true
		if _procession_elapsed + 0.00001 < contact_time:
			break
		_land_footfall(_next_footfall)
		_next_footfall += 1
	_update_footfall_marks()
	return _procession_elapsed >= _procession_duration


func _advance_procession(distance: float) -> bool:
	if distance <= 0.00001:
		return true
	var motion := _windup_toward * distance
	var destination := GroundCast.floor_point(self, global_position + motion, 0.65)
	if not destination.is_finite() or absf(destination.y - global_position.y) > MAX_FLOOR_CHANGE:
		return false
	var before := global_position
	var collision := move_and_collide(motion)
	_dash_travel += _windup_toward.dot(_flat(global_position - before))
	# A player's collision capsule can stop the stride before the raised foot lands.
	return collision == null or collision.get_collider() == _player


func _land_footfall(index: int) -> void:
	var position_on_floor := _footfalls[index]
	_footfall_marks[index].hide()
	if _flat(position_on_floor - global_position).length() > MAX_FOOT_TRANSITION_REACH * _attack_scale():
		return
	_finish_attack_cast(&"cast_end")
	StiltImpact.contact(get_parent(), position_on_floor, Vector3.UP, &"stone")
	var landed := GroundCast.target_in_footprint(self, _player, _footfall_profile, position_on_floor) \
		and _has_sight() and _damage_player()
	if _ability_trace.is_valid():
		_ability_trace.call({
			"shape": "disc", "origin": position_on_floor + Vector3.UP * ABILITY_TRACE_HEIGHT,
			"direction": _windup_toward, "reach": _footfall_profile["reach"], "hit": landed,
		})


func _update_footfall_marks() -> void:
	var elapsed := _windup_total - _attack_remaining if _attack_phase == AttackPhase.WINDUP \
		else _windup_total + _procession_elapsed
	for index in range(_next_footfall, _footfalls.size()):
		var end := _windup_total + _footfall_phases[index]
		Telegraph.set_progress(_footfall_marks[index], elapsed / end)


func _strike_progress() -> float:
	if _move_id == PROCESSION and _attack_phase == AttackPhase.DASH:
		return clampf(_procession_elapsed / _procession_duration, 0.0, 1.0)
	return super._strike_progress()


func _reset_attack() -> void:
	_clear_footfalls()
	super._reset_attack()


func _clear_footfalls() -> void:
	for mark in _footfall_marks:
		mark.hide()
	_footfalls.clear()
	_footfall_phases.clear()
	_next_footfall = 0
	_procession_elapsed = 0.0
