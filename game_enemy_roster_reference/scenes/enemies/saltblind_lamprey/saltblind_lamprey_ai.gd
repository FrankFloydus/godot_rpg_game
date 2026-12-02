extends "res://shared/combat/enemies/enemy.gd"

const FUNNEL := "salt_funnel"
const RAKE := "sucker_rake"
const DEFINITION := {
	"id": 32,
	"name": "Saltblind Lamprey",
	"level": 4,
	"family": "saltblind_lamprey",
	"weapon": "sucker jaw",
	"height": 0.88,
	"width": 0.45,
	"scale": 1.0,
	"part": "venom_sac",
	"additional_moves_level": 1,
}


func definition() -> Dictionary:
	return DEFINITION


func _update_tactical_goal(distance: float) -> void:
	if _attack_phase == AttackPhase.READY and _attack_profiles.has(FUNNEL):
		var suction: Dictionary = _attack_profiles[FUNNEL]
		var in_funnel_range := distance >= float(suction["minimum_distance"]) * _attack_scale() \
			and distance <= float(suction["start"]) * _attack_scale()
		if in_funnel_range and _attack_is_ready(FUNNEL):
			_move_id = FUNNEL
		else:
			_move_id = RAKE
		_profile = _attack_profiles[_move_id]
	super._update_tactical_goal(distance)


func _attack_is_ready(move: String) -> bool:
	if not super._attack_is_ready(move):
		return false
	# Configuration can request a ready profile before the spawn enters the tree.
	if move != FUNNEL:
		return true
	if not is_inside_tree() or not is_instance_valid(_player):
		return false
	var suction: Dictionary = _attack_profiles[FUNNEL]
	var distance := _flat(_player.global_position - global_position).length()
	return distance >= float(suction["minimum_distance"]) * _attack_scale() \
		and distance <= float(suction["start"]) * _attack_scale()


func _damage_player() -> bool:
	if _move_id != FUNNEL:
		return super._damage_player()
	if not is_instance_valid(_player) or not _player.has_method("receive_enemy_hit"):
		return false
	var toward_mouth := _flat(global_position - _player.global_position)
	var hit_ability := _attack_ability.merged({"push_direction": toward_mouth})
	var status: String = ATTACK_STATUSES[_selected_element.y]
	if _player.receive_enemy_hit(_attack_damage(), _selected_damage_type, status, self, hit_ability) != true:
		return false
	on_projectile_hit()
	return true
