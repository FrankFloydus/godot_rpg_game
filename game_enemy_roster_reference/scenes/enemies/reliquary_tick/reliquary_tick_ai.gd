extends "res://shared/combat/enemies/enemy.gd"

const SHELL_RATTLE := "reliquary_tick_shell_rattle"
const MARROWSNARE := "reliquary_tick_marrowsnare"

const DEFINITION := {
	"id": 40,
	"name": "Reliquary Tick",
	"level": 4,
	"additional_moves_level": 1,
	"family": "reliquary_tick",
	"weapon": "mouth hooks",
	"skin": "6e5038",
	"cloth": "423531",
	"accent": "b29b6d",
	"height": 1.30,
	"width": 0.52,
	"scale": 1.0,
	"part": "bone_shard",
}

var _tether_mesh: MeshInstance3D
var _tether_material: StandardMaterial3D
var _tether_active := false
var _tether_direction := Vector3.FORWARD
var _tether_reach := 0.0
var _tether_elapsed := 0.0
var _tether_time := 1.0
var _tether_damage := 0.0
var _tether_damage_type := ""
var _tether_ability: Dictionary = {}


func definition() -> Dictionary:
	return DEFINITION


func _attack_is_ready(move: String) -> bool:
	if not super._attack_is_ready(move):
		return false
	if move != SHELL_RATTLE:
		return true
	if not is_inside_tree() or not is_instance_valid(_player):
		return false
	var minimum := float(_attack_profiles[SHELL_RATTLE]["minimum_distance"]) * _attack_scale()
	return _flat(_player.global_position - global_position).length_squared() >= minimum * minimum


func _update_tactical_goal(distance: float) -> void:
	if _attack_phase == AttackPhase.READY and not _patterns.is_empty():
		_choose_profile()
	super._update_tactical_goal(distance)


func _damage_player() -> bool:
	var hit := super._damage_player()
	if hit and _move_id == MARROWSNARE and is_instance_valid(_player):
		_start_tether()
	return hit


func _start_tether() -> void:
	_tether_active = true
	_tether_direction = _windup_toward
	_tether_elapsed = 0.0
	_tether_time = maxf(0.08, float(_profile["tether_seconds"]))
	_tether_reach = float(_profile["tether_reach"]) * _attack_scale()
	_tether_damage = _attack_damage() * float(_profile["tether_damage_multiplier"])
	_tether_damage_type = _selected_damage_type
	_tether_ability = _attack_ability.merged({"definition": null}, true)
	_tether_ability["unblockable"] = true
	if not is_instance_valid(_tether_mesh):
		_create_tether_mesh()
	_update_tether_mesh(_cord_mouth(), _player.global_position + Vector3.UP * 0.74, 0.0)


func _create_tether_mesh() -> void:
	var cylinder := CylinderMesh.new()
	cylinder.height = 1.0
	cylinder.top_radius = 0.023
	cylinder.bottom_radius = 0.023
	cylinder.radial_segments = 7
	_tether_material = StandardMaterial3D.new()
	_tether_material.albedo_color = Color("#792624")
	_tether_material.emission_enabled = true
	_tether_material.emission = Color("#b84433")
	_tether_mesh = MeshInstance3D.new()
	_tether_mesh.name = "MarrowCord"
	_tether_mesh.top_level = true
	_tether_mesh.mesh = cylinder
	_tether_mesh.material_override = _tether_material
	_tether_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_tether_mesh)


func _tick_tether(delta: float) -> void:
	if not _tether_active:
		return
	if is_stunned() or not is_instance_valid(_player):
		_clear_tether()
		return
	var mouth := _cord_mouth()
	var player_point: Vector3 = _player.global_position + Vector3.UP * 0.74
	var ray := PhysicsRayQueryParameters3D.create(mouth, player_point, WORLD_LAYER)
	if global_position.distance_squared_to(_player.global_position) > _tether_reach * _tether_reach \
			or not get_world_3d().direct_space_state.intersect_ray(ray).is_empty():
		_clear_tether()
		return
	_tether_elapsed += delta
	var progress := minf(1.0, _tether_elapsed / _tether_time)
	_update_tether_mesh(mouth, player_point, progress)
	if progress < 1.0:
		return
	var landed: bool = _player.receive_enemy_hit(_tether_damage, _tether_damage_type, "", self, _tether_ability) == true
	if landed:
		on_projectile_hit()
	if _ability_trace.is_valid():
		_ability_trace.call({"shape": "line", "origin": mouth, "end": player_point, "hit": landed})
	_clear_tether()


func _update_tether_mesh(mouth: Vector3, player_point: Vector3, progress: float) -> void:
	var link := player_point - mouth
	var direction := link.normalized()
	var across := direction.cross(Vector3.FORWARD).normalized()
	if across.is_zero_approx():
		across = Vector3.RIGHT
	var thickness := lerpf(0.66, 1.35, progress)
	_tether_mesh.global_transform = Transform3D(Basis(across * thickness, link,
		across.cross(direction) * thickness), (mouth + player_point) * 0.5)
	_tether_material.emission_energy_multiplier = lerpf(0.60, 2.25, progress)
	_tether_mesh.show()


func _cord_mouth() -> Vector3:
	return global_position + _tether_direction * minf(0.57 * _size_multiplier, 0.65) \
		+ Vector3.UP * _body_height * 0.35


func _clear_tether() -> void:
	_tether_active = false
	if is_instance_valid(_tether_mesh):
		_tether_mesh.hide()


func _physics_process(delta: float) -> void:
	super._physics_process(delta)
	if not _dead:
		_tick_tether(delta)


func _steer_locomotion(to_player: Vector3, delta: float) -> Vector3:
	return Vector3.ZERO if _tether_active else super._steer_locomotion(to_player, delta)


func _reset_attack() -> void:
	if _dead:
		_clear_tether()
	super._reset_attack()
