extends "res://shared/combat/enemies/enemy.gd"

const GroundCast := preload("res://script/combat/ground_cast.gd")
const DIVE := "rattlewing_rib_dive"
const SHOVE := "rattlewing_bellows_shove"
const DEFINITION := {
	"id": 31,
	"name": "Rattlewing",
	"level": 3,
	"family": "rattlewing",
	"weapon": "wing spurs",
	"skin": "514540",
	"cloth": "423133",
	"accent": "a77e71",
	"height": 1.49,
	"width": 0.39,
	"scale": 1.0,
	"part": "bone_shard",
	"additional_moves_level": 1,
}


func definition() -> Dictionary:
	return DEFINITION


func _update_tactical_goal(distance: float) -> void:
	if _attack_phase == AttackPhase.READY and is_instance_valid(_target) and _attack_profiles.has(SHOVE):
		var shove_range := float(_attack_profiles[SHOVE].start) * _attack_scale()
		var move := SHOVE if distance <= shove_range and _attack_is_ready(SHOVE) else DIVE
		if _attack_is_ready(move):
			_move_id = move
			_profile = _attack_profiles[move]
	super._update_tactical_goal(distance)


func _begin_attack(direction: Vector3) -> void:
	if _move_id == DIVE:
		_profile = _profile.duplicate()
		var scale_factor := _attack_scale()
		var facing := direction if not direction.is_zero_approx() else -global_basis.z
		var reach := float(_profile.reach) * scale_factor
		var width := float(_profile.width) * scale_factor
		var open_length := GroundCast.open_length(self, global_position, facing, reach, width)
		_profile.reach = maxf(0.01, open_length) / scale_factor
	super._begin_attack(direction)
