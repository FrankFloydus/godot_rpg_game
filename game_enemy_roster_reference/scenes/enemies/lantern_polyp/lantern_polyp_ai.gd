extends "res://shared/combat/enemies/ranged_enemy.gd"

const GroundCast := preload("res://script/combat/ground_cast.gd")
const EclipseWarning := preload("res://scenes/enemies/lantern_polyp/eclipse_warning.gdshader")
const ECLIPSE := "lantern_polyp_eclipse"
const SIPHON := "lantern_polyp_siphon"

const DEFINITION := {
	"id": 37,
	"name": "Lantern Polyp",
	"level": 4,
	"additional_moves_level": 1,
	"family": "lantern_polyp",
	"weapon": "siphon",
	"height": 1.72,
	"width": 0.48,
	"scale": 1.0,
	"part": "cursed_ember",
	"ranged": true,
}

var _pulse_origin := Vector3.INF
var _shadow_point := Vector3.INF
var _shadow_radius := 0.0
var _glow_source := Vector3.INF
var _base_warning_material: Material
var _eclipse_material: ShaderMaterial
var _siphon_high_fired := false


func definition() -> Dictionary:
	return DEFINITION


func _is_projectile_attack() -> bool:
	# The eclipse uses a ranged encounter lane, but resolves as a light footprint.
	return _move_id == ECLIPSE or super._is_projectile_attack()


func _predict_target() -> Vector3:
	return _player.global_position + Vector3.UP * 1.05 if _move_id == ECLIPSE else super._predict_target()


func select_attack(ready_attacks: Array[String]) -> String:
	if ECLIPSE in ready_attacks and is_inside_tree() and is_instance_valid(_player):
		var distance := _flat(_player.global_position - global_position).length()
		var eclipse: Dictionary = _attack_profiles[ECLIPSE]
		if distance >= float(eclipse["minimum_start"]) and distance <= float(eclipse["start"]):
			return ECLIPSE
	return SIPHON if SIPHON in ready_attacks else super.select_attack(ready_attacks)


func _update_tactical_goal(distance: float) -> void:
	if _attack_phase == AttackPhase.READY:
		_choose_profile()
	super._update_tactical_goal(distance)


func _begin_attack(direction: Vector3) -> void:
	_clear_pulses()
	if _move_id == ECLIPSE:
		_profile = _profile.duplicate()
		_profile["offset"] = _flat(_player.global_position - global_position).length() / _attack_scale()
	super._begin_attack(direction)


func _show_ground_warning(profile: Dictionary, origin: Vector3, direction := Vector3.FORWARD) -> void:
	if _attack_phase != AttackPhase.WINDUP:
		super._show_ground_warning(profile, origin, direction)
		if _base_warning_material != null:
			_attack_warning.material_override = _base_warning_material
		return

	var scale_factor := _attack_scale()
	_pulse_origin = GroundCast.floor_point(self, origin)
	if not _pulse_origin.is_finite() or absf(_pulse_origin.y - _attack_origin.y) > 0.48:
		_pulse_origin = Vector3.INF
		return
	_glow_source = _attack_origin + direction * 0.22 * scale_factor + Vector3.UP * _body_height * 0.94
	_show_eclipse_warning(profile, direction, scale_factor)


func _show_eclipse_warning(profile: Dictionary, direction: Vector3, scale_factor: float) -> void:
	super._show_ground_warning(profile, _pulse_origin, direction)
	if _eclipse_material == null:
		_base_warning_material = _attack_warning.material_override
		_eclipse_material = ShaderMaterial.new()
		_eclipse_material.shader = EclipseWarning
	var side := 1.0 if _attack_serial % 2 == 0 else -1.0
	var offset: Vector2 = profile["shadow_offset"] * scale_factor
	offset.x *= side
	_shadow_point = _pulse_origin + direction.cross(Vector3.UP) * offset.x + direction * offset.y
	_shadow_radius = float(profile["shadow_radius"]) * scale_factor
	var reach := float(profile["reach"])
	_eclipse_material.set_shader_parameter("shadow_center", offset / reach)
	_eclipse_material.set_shader_parameter("shadow_radius", _shadow_radius / reach)
	_attack_warning.material_override = _eclipse_material


func _floor_warning_origin() -> Vector3:
	return _pulse_origin if _pulse_origin.is_finite() else super._floor_warning_origin()


func _release_attack() -> bool:
	if _move_id != ECLIPSE:
		return super._release_attack()
	if not _pulse_origin.is_finite():
		_finish_attack_cast(&"cast_cancel", "No clear floor for the pulse")
		return false
	_strike_time = 0.0
	_trace_markers = AttackAnimation.read(_model.strike_clip()) as AttackAnimation
	if _trace_markers != null:
		_start_area_trace()
		return true
	if not _commit_attack_cost(_cast_definition()):
		return false
	_attack_warning.hide()
	_finish_attack_cast(&"cast_end")
	_resolve_area_attack()
	return true


func _fire_volley() -> void:
	var opener := _attack_remaining > 0.0
	_siphon_high_fired = not opener
	var start := global_position + _windup_toward * float(_profile["mouth_forward"]) * _attack_scale()
	start.y += _body_height * float(_profile["mouth_height"])
	var height_bias := float(_profile["low_aim"]) if opener else float(_profile["high_aim"])
	var aim := _aim_position + Vector3.UP * height_bias
	_spawn_projectile(start, start.direction_to(aim), 0.82 if opener else 1.0)


func _strike_progress() -> float:
	if _attack_phase == AttackPhase.SECOND_SHOT and _move_id == SIPHON:
		var delay := float(_profile["second"])
		return lerpf(0.32, 0.72, 1.0 - clampf(_attack_remaining / delay, 0.0, 1.0))
	if _siphon_high_fired and _strike_time >= 0.0:
		return lerpf(0.72, 1.0, super._strike_progress())
	return super._strike_progress()


func _area_attack_contains_player() -> bool:
	if not GroundCast.target_in_footprint(self, _player, _warning_footprint, _pulse_origin, _windup_toward):
		return false
	if _flat(_player.global_position - _shadow_point).length_squared() < _shadow_radius * _shadow_radius:
		return false
	var ray := PhysicsRayQueryParameters3D.create(_glow_source, _player.global_position + Vector3.UP * 1.05, WORLD_LAYER)
	ray.hit_from_inside = true
	return get_world_3d().direct_space_state.intersect_ray(ray).is_empty()


func _draw_area_trace(hit: bool) -> void:
	CombatImpact.contact(get_parent(), _pulse_origin, Vector3.UP, &"arcane_fire")
	if _ability_trace.is_valid():
		_ability_trace.call({
			"shape": "disc",
			"origin": _pulse_origin + Vector3.UP * ABILITY_TRACE_HEIGHT,
			"direction": _windup_toward,
			"reach": float(_warning_footprint["reach"]),
			"hit": hit,
		})
		_ability_trace.call({
			"shape": "disc",
			"origin": _shadow_point + Vector3.UP * ABILITY_TRACE_HEIGHT,
			"direction": _windup_toward,
			"reach": _shadow_radius,
			"hit": false,
		})


func _reset_attack() -> void:
	_clear_pulses()
	super._reset_attack()


func _clear_pulses() -> void:
	_pulse_origin = Vector3.INF
	_shadow_point = Vector3.INF
	_glow_source = Vector3.INF
	_siphon_high_fired = false
