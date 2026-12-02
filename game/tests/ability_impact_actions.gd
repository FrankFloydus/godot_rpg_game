extends SceneTree
## Exercises legacy and typed impact actions through the real burst and hazard runtime.

class Target extends Node3D:
	var hits: Array[Dictionary] = []
	var statuses: Array[StringName] = []

	func take_hit(damage: Dictionary, _source: Node3D, _point: Vector3,
			_direction: Vector3, _contact: Dictionary) -> Dictionary:
		hits.append(damage)
		return {"dealt": float(damage.values()[0])}

	func receive_combat_effect(effect: EffectDefinition, _duration: float, _potency: float,
			_source: Node, _context: Dictionary) -> bool:
		statuses.append(effect.id)
		return true


var _encounter: Node3D
var _source: Node3D
var _target: Target
var _impact_runtime: GDScript
var _checks := 0
var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_impact_runtime = load("res://script/combat/ability_impact_sequence.gd") as GDScript
	_encounter = Node3D.new()
	root.add_child(_encounter)
	_source = Node3D.new()
	_encounter.add_child(_source)
	_target = Target.new()
	_encounter.add_child(_target)
	_target.position.x = 0.55
	_target.add_to_group(&"enemies")
	var floor := StaticBody3D.new()
	_encounter.add_child(floor)
	floor.position.y = -0.10
	var floor_shape := BoxShape3D.new()
	floor_shape.size = Vector3(10.0, 0.20, 10.0)
	var collider := CollisionShape3D.new()
	collider.shape = floor_shape
	floor.add_child(collider)
	await physics_frame
	await physics_frame

	var legacy := AbilityImpactAction.new()
	legacy.require_line_of_sight = false
	_fire(legacy, 40.0)
	_check(_target.hits == [{"poison": 20.0}], "Legacy bursts keep their half-hit multiplier and inherited element")

	var typed := AbilityImpactAction.new()
	typed.require_line_of_sight = false
	typed.damage_multiplier = 999.0
	typed.damage_type = "physical"
	var cold := _damage("cold", 25.0)
	var status := EffectApplication.new()
	status.effect = EffectDefinition.new()
	status.effect.id = &"impact_test_status"
	status.magnitude = 0.32
	status.duration = 1.0
	status.damaging_hit_only = true
	typed.effects = [cold, status]
	_fire(typed, 10.0)
	_check(typed.validation_error().is_empty() and _target.hits.size() == 2 and _target.hits.back() == {"cold": 25.0}
		and _target.statuses == [&"impact_test_status"], "A typed burst applies its flat Damage and then its Status")

	var scaled := _damage("cold", 0.0)
	scaled.caster_damage_multiplier = 0.25
	typed.effects.append(scaled)
	var before := _target.hits.size()
	_fire(typed, 40.0)
	_check(_target.hits.size() == before + 1 and _target.hits.back() == {"cold": 35.0},
		"Matching Damage rows combine flat and triggering-hit damage into one impact")
	typed.effects.append(_damage("fire", 1.0))
	_check(not typed.validation_error().is_empty(), "An impact rejects mixed direct damage types")
	typed.effects.pop_back()
	scaled.weapon_damage_multiplier = 1.0
	_check(not typed.validation_error().is_empty(), "An impact rejects applying weapon scaling a second time")

	var status_only := AbilityImpactAction.new()
	status_only.require_line_of_sight = false
	status_only.uses_effect_items = true
	var control := status.duplicate(false) as EffectApplication
	control.damaging_hit_only = false
	status_only.effects = [control]
	before = _target.hits.size()
	_fire(status_only, 40.0)
	_check(_target.hits.size() == before and _target.statuses.size() == 3,
		"An authored status-only impact omits direct damage")

	var hazard := AbilityImpactAction.new()
	hazard.kind = AbilityImpactAction.Kind.DELAYED_HAZARD
	hazard.require_line_of_sight = false
	hazard.uses_effect_items = true
	hazard.hazard_duration = 0.33
	hazard.warning_seconds = 0.12
	hazard.tick_interval = 0.15
	hazard.effects = [cold]
	before = _target.hits.size()
	_fire(hazard, 7.0)
	await create_timer(0.06, true, true).timeout
	_check(_target.hits.size() == before, "A hazard preserves its warning before the first tick")
	await create_timer(0.54, true, true).timeout
	_check(_target.hits.slice(before) == [{"cold": 25.0}, {"cold": 25.0}, {"cold": 25.0}],
		"Flat Hazard Damage is paid once per existing tick")

	_encounter.free()
	_impact_runtime = null
	await process_frame
	print("Ability impact actions: %d checks, %d failures" % [_checks, _failures])
	quit(int(_failures > 0))


func _fire(action: AbilityImpactAction, base_damage: float) -> void:
	var actions: Array[AbilityImpactAction] = [action]
	_impact_runtime.fire(actions, _encounter, Vector3.UP * 0.55, _source, null, null, base_damage, "poison", {})


static func _damage(element: String, magnitude: float) -> EffectApplication:
	var effect := EffectDefinition.new()
	effect.archetype = EffectDefinition.Archetype.DAMAGE
	effect.id = StringName(element + "_impact_test")
	effect.damage_type = element
	var item := EffectApplication.new()
	item.effect = effect
	item.magnitude = magnitude
	return item


func _check(condition: bool, label: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		push_error(label)
