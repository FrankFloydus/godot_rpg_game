extends "res://shared/combat/enemies/enemy.gd"

const GroundCast := preload("res://script/combat/ground_cast.gd")
const CROWN := "cinder_urchin_cinder_crown"
const CLAMP := "cinder_urchin_clinker_clamp"
const CROWN_WEDGES := 3

const DEFINITION := {
	"id": 41,
	"name": "Kilnback",
	"level": 4,
	"additional_moves_level": 1,
	"family": "cinder_urchin",
	"weapon": "shell pincers",
	"skin": "514842",
	"cloth": "714546",
	"accent": "a65b38",
	"height": 1.48,
	"width": 0.59,
	"scale": 1.0,
	"part": "cursed_ember",
}

var _crown_directions := PackedVector3Array()
var _crown_warnings: Array[MeshInstance3D] = []
var _crown_floor := Vector3.INF
var _crown_casts := 0
var _clamp_broken := false


func definition() -> Dictionary:
	return DEFINITION


func _attack_is_ready(move: String) -> bool:
	if not super._attack_is_ready(move):
		return false
	if move == CLAMP and is_inside_tree() and is_instance_valid(_player):
		var close_range := float(_attack_profiles[CLAMP]["start"]) * _attack_scale()
		return _flat(_player.global_position - global_position).length_squared() <= close_range * close_range
	return true


func take_hit(damage_by_type: Dictionary, source: Node3D, hit_point := Vector3.INF,
		impact_direction := Vector3.ZERO, weapon_contact: Dictionary = {}) -> Dictionary:
	var result := super.take_hit(damage_by_type, source, hit_point, impact_direction, weapon_contact)
	if _dead or not _attack_cast_open or _attack_phase != AttackPhase.WINDUP or _move_id != CLAMP:
		return result
	if float(result.dealt) <= 0.0 or not is_instance_valid(source) or source != _player:
		return result
	var incoming := _flat(source.global_position - _attack_origin).normalized()
	var seam_angle := deg_to_rad(float(_profile["break_angle"]))
	if incoming.dot(_windup_toward) >= cos(seam_angle):
		_clamp_broken = true
		_attack_remaining = 0.0
		if is_instance_valid(_attack_warning):
			_attack_warning.hide()
	return result


func _show_ground_warning(profile: Dictionary, origin: Vector3, direction := Vector3.FORWARD) -> void:
	if _move_id != CROWN or _attack_phase != AttackPhase.WINDUP:
		super._show_ground_warning(profile, origin, direction)
		return

	_crown_floor = GroundCast.floor_point(self, origin, 0.65)
	if not _crown_floor.is_finite():
		return
	var angle := deg_to_rad(float(_profile["crown_rotation"])) * (1.0 if _crown_casts % 2 == 0 else -1.0)
	_crown_casts += 1
	for index in CROWN_WEDGES:
		var wedge := direction.rotated(Vector3.UP, angle + TAU * float(index) / CROWN_WEDGES)
		_crown_directions.append(wedge)
		if index == _crown_warnings.size():
			var warning := Telegraph.make_node()
			add_child(warning)
			_crown_warnings.append(warning)
		Telegraph.present(_crown_warnings[index], profile, _crown_floor, wedge)


func _begin_attack(direction: Vector3) -> void:
	_clear_crown()
	_clamp_broken = false
	super._begin_attack(direction)


func _advance_windup(delta: float, to_player: Vector3) -> float:
	var progress := super._advance_windup(delta, to_player)
	for warning in _crown_warnings:
		if warning.visible:
			Telegraph.set_progress(warning, progress)
	return progress


func _release_attack() -> bool:
	if _move_id == CLAMP and _clamp_broken:
		if _commit_attack_cost(_cast_definition()):
			_finish_attack_cast(&"cast_cancel", "Exposed clinker broken")
		return true
	if _move_id == CROWN and _crown_directions.is_empty():
		_finish_attack_cast(&"cast_cancel", "No ground below the spines")
		return false
	var released := super._release_attack()
	if _move_id == CROWN and (not released or _attack_phase != AttackPhase.AREA_TRACE):
		_hide_crown_warnings()
	return released


func _advance_area_trace() -> bool:
	var finished := super._advance_area_trace()
	if _move_id == CROWN and not _attack_cast_open:
		_hide_crown_warnings()
	return finished


func _area_attack_contains_player() -> bool:
	if _move_id != CROWN:
		return super._area_attack_contains_player()
	for wedge in _crown_directions:
		if GroundCast.target_in_footprint(self, _player, _warning_footprint, _crown_floor, wedge):
			return true
	return false


func _draw_area_trace(hit: bool) -> void:
	if _move_id != CROWN:
		super._draw_area_trace(hit)
		return
	for wedge in _crown_directions:
		var reach := float(_warning_footprint["reach"])
		var impact := GroundCast.floor_point(self, _crown_floor + wedge * reach * 0.48, 0.65)
		if impact.is_finite():
			CombatImpact.contact(get_parent() as Node3D, impact, Vector3.UP, &"stone")
		if _ability_trace.is_valid():
			_ability_trace.call({
				"shape": "arc", "origin": _crown_floor + Vector3.UP * ABILITY_TRACE_HEIGHT,
				"direction": wedge, "reach": reach, "angle": float(_warning_footprint["arc"]),
				"hit": hit and GroundCast.target_in_footprint(self, _player, _warning_footprint, _crown_floor, wedge),
			})


func _reset_attack() -> void:
	_clear_crown()
	_clamp_broken = false
	super._reset_attack()


func _clear_crown() -> void:
	_hide_crown_warnings()
	_crown_directions.clear()
	_crown_floor = Vector3.INF


func _hide_crown_warnings() -> void:
	for warning in _crown_warnings:
		warning.hide()
