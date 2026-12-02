extends "res://shared/combat/enemies/enemy.gd"

const GroundCast := preload("res://script/combat/ground_cast.gd")
const SPLIT_SPIT := "saltjaw_split_spit"
const BELLY_DROP := "saltjaw_belly_drop"

const DEFINITION := {
	"id": 29,
	"name": "Saltjaw Croaker",
	"level": 2,
	"family": "saltjaw_croaker",
	"weapon": "jaw",
	"skin": "686d53",
	"cloth": "443c33",
	"accent": "a98b4e",
	"height": 0.96,
	"width": 0.45,
	"scale": 1.0,
	"part": "venom_sac",
	"additional_moves_level": 1,
}

var _spit_centers: Array[Vector3] = []
var _second_warning: MeshInstance3D


func definition() -> Dictionary:
	return DEFINITION


func select_attack(ready_attacks: Array[String]) -> String:
	if is_inside_tree() and is_instance_valid(_player):
		var distance := _flat(_player.global_position - global_position).length()
		var close_range := float(_attack_profiles[BELLY_DROP]["start"]) * _attack_scale()
		var preferred := BELLY_DROP if distance <= close_range else SPLIT_SPIT
		if preferred in ready_attacks:
			return preferred
	return super.select_attack(ready_attacks)


func _update_tactical_goal(distance: float) -> void:
	if _attack_phase == AttackPhase.READY:
		_choose_profile()
	super._update_tactical_goal(distance)


func _begin_attack(direction: Vector3) -> void:
	if _move_id == SPLIT_SPIT and is_instance_valid(_player):
		_profile = _profile.duplicate()
		var distance := _flat(_player.global_position - global_position).length()
		_profile["offset"] = clampf(distance / _attack_scale(),
			float(_profile["minimum_forward"]), float(_profile["start"]))
	super._begin_attack(direction)


func _show_ground_warning(profile: Dictionary, origin: Vector3, direction := Vector3.FORWARD) -> void:
	if _move_id != SPLIT_SPIT or _attack_phase != AttackPhase.WINDUP:
		super._show_ground_warning(profile, origin, direction)
		return
	_spit_centers.clear()
	if _attack_warning:
		_attack_warning.hide()
	_hide_second_warning()
	var lateral := direction.cross(Vector3.UP) * float(_profile["lateral_offset"]) * _attack_scale()
	for point: Vector3 in [origin - lateral, origin + lateral]:
		var travel := _flat(point - global_position)
		if GroundCast.open_length(self, global_position, travel.normalized(), travel.length(), 0.0) < travel.length() - 0.08:
			continue
		var floor := GroundCast.floor_point(self, point)
		if floor.is_finite() and absf(floor.y - global_position.y) <= 0.50:
			_spit_centers.append(floor)
	if not _spit_centers.is_empty():
		super._show_ground_warning(profile, _spit_centers[0], direction)
	if _spit_centers.size() == 2:
		if _second_warning == null:
			_second_warning = Telegraph.make_node()
			add_child(_second_warning)
		Telegraph.present(_second_warning, profile, _spit_centers[1], direction)


func _set_warning_progress(fraction: float) -> void:
	super._set_warning_progress(fraction)
	if is_instance_valid(_second_warning) and _second_warning.visible:
		Telegraph.set_progress(_second_warning, fraction)


func _area_attack_contains_player() -> bool:
	if _move_id != SPLIT_SPIT:
		return super._area_attack_contains_player()
	for center: Vector3 in _spit_centers:
		if GroundCast.target_in_footprint(self, _player, _warning_footprint, center):
			return true
	return false


func _draw_area_trace(hit: bool) -> void:
	var arena := get_parent() as Node3D
	if _move_id != SPLIT_SPIT:
		CombatImpact.contact(arena, _floor_warning_origin(), Vector3.UP, &"stone")
		super._draw_area_trace(hit)
		return
	for center: Vector3 in _spit_centers:
		CombatImpact.contact(arena, center, Vector3.UP, &"arcane_poison")
		if _ability_trace.is_valid():
			_ability_trace.call({
				"shape": "disc",
				"origin": center + Vector3.UP * ABILITY_TRACE_HEIGHT,
				"direction": _windup_toward,
				"reach": float(_warning_footprint["reach"]),
				"hit": hit and GroundCast.target_in_footprint(self, _player, _warning_footprint, center),
			})


func _release_attack() -> bool:
	var released := super._release_attack()
	if not released or _attack_phase != AttackPhase.AREA_TRACE:
		_hide_second_warning()
	return released


func _advance_area_trace() -> bool:
	var finished := super._advance_area_trace()
	if not _attack_cast_open:
		_hide_second_warning()
	return finished


func _reset_attack() -> void:
	_spit_centers.clear()
	_hide_second_warning()
	super._reset_attack()


func _hide_second_warning() -> void:
	if is_instance_valid(_second_warning):
		_second_warning.hide()
