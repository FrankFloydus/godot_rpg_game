extends RefCounted
## Resolves authored effect presets after the caster confirms a hit.

const DefaultBleed = preload("res://shared/combat/effects/bleed.tres")


static func apply_ability_on_hit(ability: AbilityDefinition, target: Node, physical_damage: float,
		total_damage: float, source: Node, context: Dictionary, rng: RandomNumberGenerator,
		base_physical_damage := 0.0, forced_bleed := false) -> bool:
	var effects := _effect_entries(ability)
	return apply_on_hit(effects, target, physical_damage, total_damage, source, context, rng,
		base_physical_damage, forced_bleed)


static func has_innate_effect(ability: AbilityDefinition) -> bool:
	for application: EffectApplication in _effect_entries(ability):
		if application.resolved_chance() > 0.0 and application.resolved_duration() > 0.0 \
				and application.has_valid_condition() and application.resolved_minimum_level() == 1 \
				and (application.has_explicit_magnitude() or application.strength_multiplier > 0.0):
			return true
	return false


static func ability_effect_details(ability: AbilityDefinition) -> Array[Dictionary]:
	var details: Array[Dictionary] = []
	for application: EffectApplication in _effect_entries(ability):
		var effect := application.effect
		if not application.has_valid_condition():
			continue
		var chance := application.resolved_chance()
		var duration := application.resolved_duration()
		var strength := application.strength_multiplier if not application.has_explicit_magnitude() else 1.0
		if chance <= 0.0 or duration <= 0.0 or strength <= 0.0:
			continue
		details.append({
			"effect": effect, "chance": chance, "duration": duration, "strength_multiplier": strength,
			"magnitude": application.magnitude, "area": application.area,
			"minimum_caster_level": application.resolved_minimum_level(),
			"physical_only": effect.requires_physical_hit() or application.physical_only,
			"damaging_hit_only": application.damaging_hit_only,
			"target_condition": application.target_condition,
			"condition_effect": application.condition_effect,
		})
	return details


static func _effect_entries(ability: AbilityDefinition) -> Array[EffectApplication]:
	if ability == null:
		return []
	return ability.effect_entries().filter(func(item: EffectApplication) -> bool:
		return item != null and item.effect != null and item.effect.archetype == EffectDefinition.Archetype.STATUS)


static func apply_on_hit(effects: Array, target: Node, physical_damage: float, total_damage: float,
		source: Node, context: Dictionary, rng: RandomNumberGenerator, base_physical_damage := 0.0,
		forced_bleed := false) -> bool:
	if not is_instance_valid(target) or not target.has_method("receive_combat_effect"):
		return false
	var granted_bleed_chance := 100.0 if forced_bleed else 0.0
	var bleed_damage_bonus := 0.0
	if base_physical_damage > 0.0 and is_instance_valid(source):
		if source.has_method("combat_bleed_chance"):
			granted_bleed_chance += source.combat_bleed_chance()
		if source.has_method("combat_bleed_damage_bonus"):
			bleed_damage_bonus = source.combat_bleed_damage_bonus()

	var applied := false
	for entry: Variant in effects:
		var application := entry as EffectApplication
		if application == null and entry is EffectDefinition:
			application = EffectApplication.new()
			application.effect = entry
		if application == null or application.effect == null \
				or application.effect.archetype != EffectDefinition.Archetype.STATUS:
			continue
		var radius := 0.0 if bool(context.get("effect_area_resolved", false)) else application.area
		for receiver in _status_recipients(target, source, radius):
			if not application_applies(application, receiver, physical_damage, total_damage, source, rng, false):
				continue
			var extra_chance := granted_bleed_chance if receiver == target else 0.0
			if receiver == target and application.effect is BleedEffectDefinition:
				granted_bleed_chance = 0.0
			if _apply_status(application, receiver, physical_damage, total_damage, source, context, rng,
					base_physical_damage, extra_chance, bleed_damage_bonus):
				applied = true
	if granted_bleed_chance > 0.0 and _apply_bleed(DefaultBleed, granted_bleed_chance, base_physical_damage,
			bleed_damage_bonus, target, source, context, rng):
		applied = true
	return applied


static func application_applies(application: EffectApplication, target: Node, physical_damage: float,
		total_damage: float, source: Node, rng: RandomNumberGenerator, roll_chance := true) -> bool:
	if application == null or application.effect == null or not is_instance_valid(target):
		return false
	var caster_level := 1
	if is_instance_valid(source) and source.has_method("combat_ability_level"):
		caster_level = maxi(1, int(source.combat_ability_level()))
	return caster_level >= application.resolved_minimum_level() \
		and (not application.effect.requires_physical_hit() or physical_damage > 0.0 \
			or (application.effect is BleedEffectDefinition and not application.has_explicit_magnitude())) \
		and _matches_conditions(application, target, physical_damage, total_damage) \
		and (not roll_chance or _roll_chance(application.resolved_chance(), rng))


static func _status_recipients(target: Node, source: Node, radius: float) -> Array[Node]:
	var recipients: Array[Node] = [target]
	if radius <= 0.0 or not target is Node3D or not target.is_inside_tree():
		return recipients
	for group: StringName in [&"enemies", &"companions", &"player"]:
		if not target.is_in_group(group):
			continue
		for candidate: Node in target.get_tree().get_nodes_in_group(group):
			if candidate == target or candidate == source or not candidate is Node3D \
					or not candidate.has_method("receive_combat_effect"):
				continue
			if candidate.global_position.distance_squared_to(target.global_position) <= radius * radius:
				recipients.append(candidate)
		break
	return recipients


static func _apply_status(application: EffectApplication, target: Node, physical_damage: float,
		total_damage: float, source: Node, context: Dictionary, rng: RandomNumberGenerator,
		base_physical_damage: float, extra_bleed_chance: float, bleed_damage_bonus: float) -> bool:
	var effect := application.effect
	var duration := application.resolved_duration()
	if duration <= 0.0:
		return false
	var explicit := application.has_explicit_magnitude()
	var chance := application.resolved_chance()
	var strength := application.strength_multiplier
	if effect is BleedEffectDefinition:
		chance += extra_bleed_chance
		if not explicit:
			return _apply_bleed(effect, chance, base_physical_damage, bleed_damage_bonus, target, source,
				context, rng, duration, strength)
	var hit_damage := physical_damage if effect.requires_physical_hit() else total_damage
	var preset := effect
	var potency := application.magnitude
	if explicit:
		preset = _preset_with_magnitude(effect, potency)
	else:
		potency = effect.on_hit_potency(hit_damage)
		if not is_equal_approx(duration, effect.duration) and effect is DamageOverTimeEffectDefinition:
			potency = effect.potency_over_duration(hit_damage, duration)
		potency *= strength
		preset = _scaled_preset(effect, strength)
		if not is_same(effect, preset):
			potency = preset.on_hit_potency(hit_damage)
	if (effect.deals_periodic_damage() and potency <= 0.0) or not _roll_chance(chance, rng):
		return false
	var effect_context := context
	if not explicit and not effect.damage_type.is_empty():
		effect_context = context.merged({"potency_includes_level_gap": true}, true)
	return target.receive_combat_effect(preset, duration, potency, source, effect_context)


static func _preset_with_magnitude(effect: EffectDefinition, magnitude: float) -> EffectDefinition:
	if effect is ChillEffectDefinition or effect is ShockEffectDefinition:
		var tuning := effect.on_hit_potency(0.0)
		if tuning > 0.0:
			return _scaled_preset(effect, magnitude / tuning)
		var preset := effect.duplicate() as EffectDefinition
		if preset is ChillEffectDefinition:
			preset.movement_speed_multiplier = maxf(0.0, 1.0 - magnitude)
		elif preset is ShockEffectDefinition:
			preset.damage_taken_multiplier = 1.0 + magnitude
		return preset
	if effect is EnrageEffectDefinition:
		return _scaled_preset(effect, magnitude)
	return effect


static func _apply_bleed(effect: BleedEffectDefinition, chance: float, base_physical_damage: float,
		damage_bonus: float, target: Node, source: Node, context: Dictionary, rng: RandomNumberGenerator,
		duration := -1.0, strength := 1.0) -> bool:
	if base_physical_damage <= 0.0:
		return false
	var seconds := effect.duration if duration < 0.0 else duration
	var potency := effect.damage_per_second(base_physical_damage, damage_bonus, seconds) * strength
	return potency > 0.0 and _roll_chance(chance, rng) \
		and target.receive_combat_effect(effect, seconds, potency, source, context)


static func _matches_conditions(application: EffectApplication, target: Node, physical_damage: float,
		total_damage: float) -> bool:
	if (not application.has_explicit_magnitude() and application.strength_multiplier <= 0.0) \
			or (application.physical_only and physical_damage <= 0.0) \
			or (application.damaging_hit_only and total_damage <= 0.0):
		return false
	if application.target_condition == EffectApplication.TargetCondition.ALWAYS:
		return true
	if not application.has_valid_condition():
		return false
	match application.target_condition:
		EffectApplication.TargetCondition.HAS_EFFECT:
			return _target_has_effect(target, application.condition_effect.id)
		EffectApplication.TargetCondition.MISSING_EFFECT:
			return not _target_has_effect(target, application.condition_effect.id)
	return false


static func _target_has_effect(target: Node, id: StringName) -> bool:
	if id == &"stunned" and target.has_method("is_stunned"):
		return target.is_stunned()
	if target.has_method("has_combat_effect"):
		return target.has_combat_effect(String(id))
	if target.has_method("active_statuses"):
		for status: Dictionary in target.active_statuses():
			if status.get("id") == id:
				return true
	return false


static func _scaled_preset(effect: EffectDefinition, strength: float) -> EffectDefinition:
	if is_equal_approx(strength, 1.0):
		return effect
	# These effects read their concrete definition's tuning while active.
	if effect is ChillEffectDefinition:
		var adjusted := effect.duplicate() as ChillEffectDefinition
		adjusted.movement_speed_multiplier = maxf(0.0, 1.0 - (1.0 - effect.movement_speed_multiplier) * strength)
		return adjusted
	if effect is ShockEffectDefinition:
		var adjusted := effect.duplicate() as ShockEffectDefinition
		adjusted.damage_taken_multiplier = 1.0 + (effect.damage_taken_multiplier - 1.0) * strength
		return adjusted
	if effect is EnrageEffectDefinition:
		var adjusted := effect.duplicate() as EnrageEffectDefinition
		adjusted.attack_speed_bonus_percent *= strength
		adjusted.damage_bonus_percent *= strength
		return adjusted
	return effect


static func _roll_chance(chance: float, rng: RandomNumberGenerator) -> bool:
	return chance >= 100.0 or (chance > 0.0 and rng != null and rng.randf() * 100.0 < chance)
