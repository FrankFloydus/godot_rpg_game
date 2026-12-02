extends "res://shared/combat/enemies/ranged_enemy.gd"

const BARB := "spindle_tendon_line"
const CROSS := "spindle_cross_stitch"
const DEFINITION := {
	"id": 36,
	"name": "Suture Spindle",
	"level": 4,
	"family": "suture_spindle",
	"weapon": "suture needles",
	"skin": "56352f",
	"cloth": "8b6555",
	"accent": "c1aa7d",
	"height": 1.76,
	"width": 0.45,
	"scale": 1.0,
	"part": "spider_silk",
	"additional_moves_level": 1,
	"ranged": true,
}


func definition() -> Dictionary:
	return DEFINITION


func select_attack(ready_attacks: Array[String]) -> String:
	if CROSS in ready_attacks and is_instance_valid(_target) and is_inside_tree():
		var close_range := float(_attack_profiles[CROSS]["start"]) * _attack_scale()
		if _flat(_target.global_position - global_position).length_squared() <= close_range * close_range:
			return CROSS
	if BARB in ready_attacks:
		return BARB
	return super.select_attack(ready_attacks)


func _update_tactical_goal(distance: float) -> void:
	if _attack_phase == AttackPhase.READY and not _patterns.is_empty():
		_choose_profile()
	super._update_tactical_goal(distance)


func _fire_volley() -> void:
	var start := global_position + Vector3.UP * _body_height * 0.64 + _windup_toward * 0.62 * _attack_scale()
	_spawn_projectile(start, start.direction_to(_aim_position))
