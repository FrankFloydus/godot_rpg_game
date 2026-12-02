extends "res://shared/combat/enemies/ranged_enemy.gd"

const PIN := "marrow_kite_crooked_recall"

const DEFINITION := {
	"id": 42,
	"name": "Ossuary Shrike",
	"level": 4,
	"additional_moves_level": 1,
	"family": "marrow_kite",
	"weapon": "hooked beak",
	"skin": "74665d",
	"cloth": "463e3a",
	"accent": "b4a180",
	"height": 1.73,
	"width": 0.46,
	"scale": 1.0,
	"part": "bone_shard",
	"ranged": true,
}


func definition() -> Dictionary:
	return DEFINITION


func _attack_is_ready(move: String) -> bool:
	if not super._attack_is_ready(move):
		return false
	if move == PIN and is_inside_tree() and is_instance_valid(_player):
		var close_range := float(_attack_profiles[PIN]["start"]) * _attack_scale()
		return _flat(_player.global_position - global_position).length_squared() <= close_range * close_range
	return true


func select_attack(ready_attacks: Array[String]) -> String:
	return PIN if PIN in ready_attacks else super.select_attack(ready_attacks)


func _update_tactical_goal(distance: float) -> void:
	if _attack_phase == AttackPhase.READY and not _patterns.is_empty():
		_choose_profile()
	super._update_tactical_goal(distance)
