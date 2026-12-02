extends "res://shared/combat/enemies/ranged_enemy.gd"

const RIME_CROSSFIRE := "pallid_aftertone"
const FRILL_DRAW := "pallid_frill_draw"

const DEFINITION := {
	"id": 43,
	"name": "Pallid Bell",
	"level": 4,
	"family": "pallid_bell",
	"weapon": "feeding fringe",
	"height": 1.55,
	"width": 0.64,
	"scale": 1.0,
	"part": "bone_shard",
	"additional_moves_level": 1,
	"ranged": true,
}


func definition() -> Dictionary:
	return DEFINITION


func _update_tactical_goal(distance: float) -> void:
	if _attack_phase == AttackPhase.READY and not _patterns.is_empty():
		_choose_profile()
	super._update_tactical_goal(distance)


func select_attack(ready_attacks: Array[String]) -> String:
	if is_instance_valid(_target) and is_inside_tree():
		var reach := float(_attack_profiles[FRILL_DRAW]["start"]) * _attack_scale()
		var is_close := _flat(_target.global_position - global_position).length_squared() <= reach * reach
		if is_close and FRILL_DRAW in ready_attacks:
			return FRILL_DRAW
		if not is_close and RIME_CROSSFIRE in ready_attacks:
			return RIME_CROSSFIRE
	return super.select_attack(ready_attacks)


func _fire_volley() -> void:
	if _move_id != RIME_CROSSFIRE:
		super._fire_volley()
		return
	var mouth := global_position + Vector3.UP * (_body_height * 0.42) \
		+ _windup_toward * (0.62 * _size_multiplier)
	var cheek_offset := _windup_toward.cross(Vector3.UP) * float(_profile["cheek_spacing"]) * _size_multiplier
	for offset: Vector3 in [-cheek_offset, cheek_offset]:
		var start := mouth + offset
		_spawn_projectile(start, start.direction_to(_aim_position), 0.5)


func _damage_player() -> bool:
	if _move_id != FRILL_DRAW:
		return super._damage_player()
	if not _player.has_method("receive_enemy_hit"):
		return false
	var mouth := global_position + _windup_toward * (0.40 * _attack_scale())
	var toward_mouth := _flat(mouth - _player.global_position)
	var ability := _attack_ability.merged({"push_direction": toward_mouth})
	var status: String = ATTACK_STATUSES[_selected_element.y]
	if _player.receive_enemy_hit(_attack_damage(), _selected_damage_type, status, self, ability) != true:
		return false
	on_projectile_hit()
	return true

