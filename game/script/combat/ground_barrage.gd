class_name GroundBarrage
extends Node3D
## Resolves repeated, stationary ground marks over an enemy's channel.

signal meteor_landed(origin: Vector3, hit: bool)
signal channel_finished

const GroundCast := preload("res://script/combat/ground_cast.gd")
const Telegraph := preload("res://shared/combat/effects/enemy_telegraph.gd")
const TelegraphScene := preload("res://shared/combat/effects/enemy_telegraph.tscn")
const CombatImpact := preload("res://shared/combat/effects/combat_impact.gd")
const Cues := preload("res://script/combat/ability_presentation_runtime.gd")
const ImpactSequence := preload("res://script/combat/ability_impact_sequence.gd")
const IMPACT_LIFT := 0.045
const FALL_HEIGHT := 3.8
const APPROACH_DISTANCE := 2.25
const METEOR_RADIUS := 0.18
const WARNING_LEAD := 0.22
const BURST_SECONDS := 0.38
const CLOCK_EPSILON := 0.000001

## Default visual in flight when the delivery inherits this controller's art.
@export var default_meteor_scene: PackedScene
## Default impact burst when the delivery inherits this controller's art.
@export var default_impact_scene: PackedScene

var _caster: Node3D
var _recipient: Node3D
var _warning: Node3D
var _meteor: Node3D
var _burst: Node3D
var _procedural_warning := false
var _warning_cue: Node3D
var _flight_cue: Node3D
var _definition: AbilityDefinition
var _footprint: Dictionary
var _ability: Dictionary
var _trace: Callable
var _direction := Vector3.FORWARD
var _landing := Vector3.INF
var _fall_start := Vector3.ZERO
var _first_target_position := Vector3.ZERO
var _sample_target_each_impact := true
var _damage := 0.0
var _damage_type := ""
var _interval := 1.0
var _warning_seconds := 0.78
var _count := 0
var _landed := 0
var _age := 0.0
var _burst_age := BURST_SECONDS
var _armed := false
var _active := false
var _descending := false


func _ready() -> void:
	top_level = true
	set_physics_process(false)


func start(caster: Node3D, recipient: Node3D, direction: Vector3, profile: Dictionary,
		damage: float, damage_type: String, ability: Dictionary, trace: Callable) -> void:
	_caster = caster
	_recipient = recipient
	_direction = _flat(direction).normalized()
	_footprint = {"shape": "disc", "reach": maxf(0.10, float(profile["reach"]))}
	_interval = maxf(0.10, float(profile["meteor_interval"]))
	_warning_seconds = clampf(float(profile["impact_warning"]), 0.05, _interval)
	_count = maxi(1, int(profile["meteor_count"]))
	_damage = damage
	_damage_type = damage_type
	_ability = ability.duplicate()
	_ability["primary_ground_hit"] = true
	_ability["world_impact_presentation"] = true
	_definition = ability.get("definition") as AbilityDefinition
	var delivery := _definition.delivery if _definition != null else null
	_sample_target_each_impact = delivery == null or delivery.sample_target_each_impact
	_first_target_position = recipient.global_position
	_prepare_visuals(delivery)
	_trace = trace
	_active = true
	_arm_meteor()
	set_physics_process(true)


func is_active() -> bool:
	return _active


func impact_origin() -> Vector3:
	return _landing


func impact_count() -> int:
	return _landed


func stop() -> void:
	_active = false
	set_physics_process(false)
	_stop_impact_cues()
	hide()
	queue_free()


func _physics_process(delta: float) -> void:
	if not is_instance_valid(_recipient) or not is_instance_valid(_caster):
		stop()
		return
	if _recipient.get("gameplay_enabled") == false:
		return
	_advance_burst(delta)
	if not _active:
		if _burst_age >= BURST_SECONDS:
			stop()
		return
	_age += delta
	if _armed:
		var since_mark := _age - _interval * float(_landed)
		if _landing.is_finite():
			_show_descent(clampf(since_mark / _warning_seconds, 0.0, 1.0))
		if since_mark + CLOCK_EPSILON >= _warning_seconds:
			_land_meteor()
	if not _active or _age + CLOCK_EPSILON < _interval * float(_landed):
		return
	if _landed >= _count:
		_active = false
		channel_finished.emit()
	elif not _armed:
		_arm_meteor()


func _arm_meteor() -> void:
	_armed = true
	_descending = false
	var target_position := _recipient.global_position if _sample_target_each_impact else _first_target_position
	var target := GroundCast.floor_point(self, target_position)
	if not target.is_finite() or target.y > target_position.y + METEOR_RADIUS:
		return
	_landing = target
	if _procedural_warning:
		Telegraph.present(_warning as MeshInstance3D, _footprint, _landing)
	else:
		_warning.global_position = _landing + Vector3.UP * Telegraph.FLOOR_LIFT
		var radius := float(_footprint["reach"])
		_warning.scale = Vector3(radius, 1.0, radius)
		_warning.show()
	_warning.reset_physics_interpolation()
	_warning_cue = Cues.start_attached(_definition, AbilityCue.Event.WARNING, _warning, Vector3.ZERO, false)
	var base := _landing + Vector3.UP * METEOR_RADIUS
	var approach := Vector3.UP * FALL_HEIGHT - _direction * APPROACH_DISTANCE
	var ray := PhysicsRayQueryParameters3D.create(base, base + approach, GroundCast.WORLD_COLLISION)
	var ceiling := get_world_3d().direct_space_state.intersect_ray(ray)
	_fall_start = base + approach
	if not ceiling.is_empty():
		var ray_direction := approach.normalized()
		var clearance := METEOR_RADIUS / maxf(0.1, absf(ray_direction.dot(ceiling.normal)))
		var available := maxf(0.0, base.distance_to(ceiling.position) - clearance)
		_fall_start = base + ray_direction * available
	_meteor.global_position = _fall_start
	_meteor.global_basis = Basis(Quaternion(Vector3.UP, approach.normalized()))
	_meteor.reset_physics_interpolation()


func _show_descent(phase: float) -> void:
	if _procedural_warning:
		Telegraph.set_progress(_warning as MeshInstance3D, phase)
	var fall := inverse_lerp(WARNING_LEAD, 1.0, maxf(phase, WARNING_LEAD))
	var base := _landing + Vector3.UP * METEOR_RADIUS
	_meteor.global_position = _fall_start.lerp(base, pow(fall, 1.38))
	_meteor.visible = phase >= WARNING_LEAD
	if _meteor.visible and not _descending:
		_descending = true
		_flight_cue = Cues.start_attached(_definition, AbilityCue.Event.FLIGHT, _meteor)


func _clear_segment(from: Vector3, to: Vector3) -> bool:
	var offset := _flat(to - from)
	var distance := offset.length()
	return distance <= 0.01 or GroundCast.open_length(self, from, offset / distance,
		distance, 0.0, 0.24) >= distance - 0.05


func _land_meteor() -> void:
	var hit := false
	if _landing.is_finite():
		if (_recipient.get("combat_enabled") != false
				and _recipient.has_method("receive_ground_damage")
				and GroundCast.target_in_footprint(self, _recipient, _footprint, _landing)
				and _clear_segment(_landing, _recipient.global_position)):
			hit = _recipient.receive_ground_damage(_damage, _damage_type, _caster, _ability) == true
		var world := _caster.get_parent() as Node3D
		if not Cues.replaces_visual(_definition, AbilityCue.Event.IMPACT):
			var surface := &"stone" if _damage_type == "physical" else StringName("arcane_" + _damage_type)
			CombatImpact.contact(world, _landing, Vector3.UP, surface)
		Cues.play_at(_definition, AbilityCue.Event.IMPACT, world, _landing)
		if _definition != null and _definition.delivery != null and not _definition.delivery.on_impact.is_empty():
			ImpactSequence.fire(_definition.delivery.on_impact, world, _landing, _caster,
				_recipient, _recipient if hit else null, _damage, _damage_type, _ability, _trace)
		if _trace.is_valid():
			_trace.call({"shape": "disc", "origin": _landing + Vector3.UP * IMPACT_LIFT,
				"direction": Vector3.FORWARD, "reach": float(_footprint["reach"]), "hit": hit})
		if _burst != null:
			_burst.global_position = _landing + Vector3.UP * (IMPACT_LIFT + 0.04)
			_burst.reset_physics_interpolation()
		_burst_age = 0.0
		_advance_burst(0.0)
	_landed += 1
	meteor_landed.emit(_landing, hit)
	_meteor.hide()
	_warning.hide()
	_stop_impact_cues()
	_landing = Vector3.INF
	_armed = false


func _advance_burst(delta: float) -> void:
	_burst_age += delta
	if _burst == null:
		return
	if _burst_age >= BURST_SECONDS:
		_burst.hide()
		return
	var phase := _burst_age / BURST_SECONDS
	var extent := float(_footprint["reach"]) * lerpf(0.29, 1.06, smoothstep(0.0, 1.0, phase))
	_burst.scale = Vector3(extent, 1.0, extent)
	if _burst is GeometryInstance3D:
		(_burst as GeometryInstance3D).set_instance_shader_parameter(&"intensity", 1.0 - phase)
	_burst.show()


func _prepare_visuals(delivery: AbilityDelivery) -> void:
	var warning := TelegraphScene
	var meteor := default_meteor_scene
	var impact := default_impact_scene
	if delivery != null:
		warning = delivery.warning_scene if delivery.warning_scene != null else warning
		meteor = delivery.meteor_scene if delivery.meteor_scene != null else meteor
		impact = delivery.impact_scene if delivery.impact_scene != null else impact
	_procedural_warning = warning == TelegraphScene
	if Cues.replaces_visual(_definition, AbilityCue.Event.WARNING):
		warning = null
		_procedural_warning = false
	if Cues.replaces_visual(_definition, AbilityCue.Event.FLIGHT):
		meteor = null
	if Cues.replaces_visual(_definition, AbilityCue.Event.IMPACT):
		impact = null
	_warning = _add_visual(warning, "ImpactWarning")
	_meteor = _add_visual(meteor, "Meteor")
	if impact != null:
		_burst = _add_visual(impact, "ImpactRim")


func _add_visual(scene: PackedScene, node_name: StringName) -> Node3D:
	var instance := scene.instantiate() if scene != null and scene.can_instantiate() else null
	var visual := instance as Node3D
	if visual == null:
		if instance != null:
			instance.free()
		visual = Node3D.new()
	visual.name = node_name
	visual.hide()
	add_child(visual)
	return visual


func _stop_impact_cues() -> void:
	Cues.stop(_warning_cue)
	Cues.stop(_flight_cue)
	_warning_cue = null
	_flight_cue = null


func _flat(value: Vector3) -> Vector3:
	return Vector3(value.x, 0.0, value.z)
