extends Node3D
## Resolves an authored projectile burst or a short floor hazard in its encounter.

const Presentation := preload("res://script/combat/ability_presentation_runtime.gd")
const GroundCast := preload("res://script/combat/ground_cast.gd")
const Telegraph := preload("res://shared/combat/effects/enemy_telegraph.gd")
const HitEffects := preload("res://script/combat/hit_effects.gd")
const CLOCK_EPSILON := 0.000001
const LOS_LIFT := Vector3.UP * 0.24
const TARGET_LIFT := Vector3.UP * 0.55

var _action: AbilityImpactAction
var _source: WeakRef
var _player_target: WeakRef
var _excluded_target: WeakRef
var _damage := 0.0
var _element := ""
var _context: Dictionary
var _lethal_impact: LethalImpactProfile
var _footprint: Dictionary
var _warning: MeshInstance3D
var _age := 0.0
var _next_tick := 0.0
var _rng := RandomNumberGenerator.new()
var _trace := Callable()


## Pass the encounter's player for hostile actions. Player-cast actions omit that argument.
static func fire(actions: Array[AbilityImpactAction], encounter: Node3D, at: Vector3,
		source: Node3D, player_target: Node3D, direct_target: Node3D, damage: float,
		damage_type: String, context: Dictionary, trace: Callable = Callable()) -> void:
	if actions.is_empty() or not is_instance_valid(encounter) or not encounter.is_inside_tree() \
			or encounter.is_queued_for_deletion() or not at.is_finite():
		return
	for action in actions:
		if action == null:
			continue
		var sequence := new()
		encounter.add_child(sequence)
		sequence._start(action, at, source, player_target, direct_target, damage, damage_type, context, trace)


func _start(action: AbilityImpactAction, at: Vector3, source: Node3D, player_target: Node3D,
		direct_target: Node3D, damage: float, damage_type: String, context: Dictionary, trace: Callable) -> void:
	_action = action
	_source = weakref(source)
	if is_instance_valid(player_target):
		_player_target = weakref(player_target)
	if not action.include_direct_target and is_instance_valid(direct_target):
		_excluded_target = weakref(direct_target)
	_damage = maxf(0.0, action.damage_amount(damage))
	_element = action.primary_damage_type(damage_type)
	_context = context.duplicate()
	var ability := context.get("definition") as AbilityDefinition
	if ability != null:
		_lethal_impact = ability.lethal_impact
	# Keep the original Combat Log identity while resolving only this action's own payload.
	_context.erase("definition")
	_trace = trace
	if is_instance_valid(source) and source.has_method("combat_ability_level"):
		_context["source_level"] = source.combat_ability_level()
	_footprint = {"shape": "disc", "reach": maxf(0.1, action.radius)}
	top_level = true
	global_position = at
	if action.kind == AbilityImpactAction.Kind.AREA_BURST:
		_resolve_tick()
		queue_free()
		return
	var floor := GroundCast.floor_point(self, at)
	if not floor.is_finite() or floor.y > at.y + 0.15:
		queue_free()
		return
	global_position = floor
	_age = -maxf(0.0, action.warning_seconds)
	_warning = Telegraph.make_node()
	add_child(_warning)
	Telegraph.present(_warning, _footprint, floor)
	Telegraph.set_progress(_warning, 0.0 if _age < 0.0 else 1.0)
	Presentation.play_cue_at(action.warning_presentation, get_parent(), floor)


func _physics_process(delta: float) -> void:
	if is_queued_for_deletion():
		return
	_age += delta
	if _age < 0.0:
		Telegraph.set_progress(_warning, 1.0 + _age / _action.warning_seconds)
		return
	Telegraph.set_progress(_warning, 1.0)
	var end := maxf(0.0, _action.hazard_duration)
	while _next_tick <= _age + CLOCK_EPSILON and (_next_tick < end or is_zero_approx(_next_tick)):
		_resolve_tick()
		_next_tick += maxf(0.10, _action.tick_interval)
	if _age >= end:
		queue_free()


func _resolve_tick() -> void:
	Presentation.play_cue_at(_action.impact_presentation, get_parent(), global_position)
	var source := _source.get_ref() as Node3D if _source != null else null
	var hit := false
	if _player_target != null:
		hit = _damage_target(_player_target.get_ref() as Node3D, source)
	else:
		for enemy in get_tree().get_nodes_in_group(&"enemies"):
			hit = _damage_target(enemy as Node3D, source) or hit
	if _trace.is_valid():
		_trace.call({"shape": "disc", "origin": global_position + Vector3.UP * 0.04,
			"direction": Vector3.FORWARD, "reach": _footprint.reach, "hit": hit})


func _damage_target(target: Node3D, source: Node3D) -> bool:
	if not is_instance_valid(target) or not target.is_inside_tree() or target.is_queued_for_deletion() or target == source \
			or (_excluded_target != null and target == _excluded_target.get_ref()) \
			or target.get_world_3d() != get_world_3d() or not _contains_target(target):
		return false
	var landed := 0.0
	if _damage > 0.0 and _player_target != null and target.has_method("receive_ground_damage"):
		var previous := float(target.life) + float(target.ward)
		if target.receive_ground_damage(_damage, _element, source, _context):
			landed = clampf(previous - float(target.life) - float(target.ward), 0.0, previous)
	elif _damage > 0.0 and _player_target == null and target.has_method("take_hit"):
		var contact := {"lethal_impact": _lethal_impact} if _lethal_impact != null else {}
		var result: Dictionary = target.take_hit({_element: _damage}, source,
			target.global_position + TARGET_LIFT, target.global_position - global_position, contact)
		landed = float(result.get("dealt", 0.0))
		if is_instance_valid(source) and source.has_method("report_enemy_hit"):
			source.report_enemy_hit(target, target.global_position + TARGET_LIFT, result, _context, false)
	var applied := false
	if _action.has_status_effects():
		var physical := landed if _element == "physical" else 0.0
		applied = HitEffects.apply_on_hit(_action.effects, target, physical, landed, source, _context, _rng,
			_damage if physical > 0.0 else 0.0)
	return landed > 0.0 or applied


func _contains_target(target: Node3D) -> bool:
	var center := target.global_position + TARGET_LIFT
	var is_hazard := _action.kind == AbilityImpactAction.Kind.DELAYED_HAZARD
	if is_hazard:
		if not GroundCast.target_in_footprint(self, target, _footprint, global_position):
			return false
	elif global_position.distance_squared_to(center) > _footprint.reach * _footprint.reach:
		return false
	if not _action.require_line_of_sight:
		return true
	var start := global_position + LOS_LIFT if is_hazard else global_position
	if start.distance_squared_to(center) <= 0.001:
		return true
	# Start a few centimeters away from the contact surface, along the path being tested.
	var offset_start := start.move_toward(center, 0.035)
	var ray := PhysicsRayQueryParameters3D.create(offset_start, center, GroundCast.WORLD_COLLISION)
	ray.hit_from_inside = true
	return get_world_3d().direct_space_state.intersect_ray(ray).is_empty()
