extends "res://shared/combat/enemies/enemy.gd"

const PALL_BREAK := "shroudback_pall_break"
const Impact := preload("res://shared/combat/effects/combat_impact.gd")

const DEFINITION := {
	"id": 30,
	"name": "Shroudback",
	"level": 4,
	"additional_moves_level": 1,
	"family": "shroudback",
	"weapon": "beak",
	"skin": "68634e",
	"cloth": "aaa18a",
	"accent": "9e7954",
	"height": 1.05,
	"width": 0.55,
	"scale": 1.0,
	"part": "bone_shard",
}


func definition() -> Dictionary:
	return DEFINITION


func _attack_is_ready(move: String) -> bool:
	if move == PALL_BREAK and is_instance_valid(_player) and is_inside_tree():
		var reach := float(_attack_profiles[PALL_BREAK].start) * _attack_scale()
		if _flat(_player.global_position - global_position).length_squared() > reach * reach:
			return false
	return super._attack_is_ready(move)


func take_hit(damage_by_type: Dictionary, source: Node3D, hit_point := Vector3.INF,
		impact_direction := Vector3.ZERO, weapon_contact: Dictionary = {}) -> Dictionary:
	var physical := float(damage_by_type.get("physical", 0.0))
	if physical <= 0.0 or not _pall_shields_from(source, impact_direction):
		return super.take_hit(damage_by_type, source, hit_point, impact_direction, weapon_contact)
	var mitigated := damage_by_type.duplicate()
	mitigated["physical"] = physical * (1.0 - clampf(float(_profile.get("front_protection", 0.0)), 0.0, 0.95))
	return super.take_hit(mitigated, source, hit_point, impact_direction, weapon_contact)


func _pall_shields_from(source: Node3D, travel: Vector3) -> bool:
	if _attack_phase != AttackPhase.WINDUP or _move_id != PALL_BREAK:
		return false
	var direction := Vector3.ZERO
	if is_instance_valid(source) and source.is_inside_tree():
		direction = _flat(source.global_position - global_position).normalized()
	if direction.is_zero_approx():
		direction = -_flat(travel).normalized()
	if direction.is_zero_approx():
		return false
	var guard_angle := clampf(float(_profile.get("front_guard_angle", 0.0)), 0.0, 89.0)
	return direction.dot(_windup_toward) >= cos(deg_to_rad(guard_angle))


func _finish_attack_cast(kind: StringName, detail := "") -> void:
	var stomps := _attack_cast_open and kind == &"cast_end" and _move_id == PALL_BREAK
	super._finish_attack_cast(kind, detail)
	if stomps:
		var footprint := _attack_origin + _windup_toward * (0.50 * _attack_scale())
		Impact.contact(get_parent() as Node3D, footprint, Vector3.UP, &"stone")
