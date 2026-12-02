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
	for entry: Variant in _effect_entries(ability):
		var application := entry as EffectApplication
		if application != null:
			if application.effect != null and application.resolved_chance() > 0.0 \
					and application.resolved_duration() > 0.0 and application.has_valid_condition() \
					and application.resolved_minimum_level() == 1 and application.strength_multiplier > 0.0:
				return true
		else:
			var effect := entry as EffectDefinition
			if effect != null and effect.chance > 0.0 and effect.minimum_on_hit_level() == 1:
				return true
	return false


static func ability_effect_details(ability: AbilityDefinition) -> Array[Dictionary]:
	var details: Array[Dictionary] = []
	for entry: Variant in _effect_entries(ability):
		var application := entry as EffectApplication
		var effect := application.effect if application != null else entry as EffectDefinition
		if effect == null or (application != null and not application.has_valid_condition()):
			continue
		var chance := application.resolved_chance() if application != null else effect.chance
		var duration := application.resolved_duration() if application != null else effect.duration
		var strength := application.strength_multiplier if application != null else 1.0
		if chance <= 0.0 or duration <= 0.0 or strength <= 0.0:
			continue
		details.append({
			"effect": effect, "chance": chance, "duration": duration, "strength_multiplier": strength,
			"minimum_caster_level": application.resolved_minimum_level() if application != null else effect.minimum_on_hit_level(),
			"physical_only": effect.requires_physical_hit() or (application != null and application.physical_only),
			"damaging_hit_only": application != null and application.damaging_hit_only,
			"target_condition": application.target_condition if application != null else EffectApplication.TargetCondition.ALWAYS,
			"condition_effect": application.condition_effect if application != null else null,
		})
	return details


static func _effect_entries(ability: AbilityDefinition) -> Array:
	if ability == null:
		return []
	if ability.effect_applications.is_empty():
		return ability.on_hit_effects
	var replacements: Dictionary[StringName, Array] = {}
	for application: EffectApplication in ability.effect_applications:
		if application != null and application.effect != null:
			var id := application.effect.id
			if not replacements.has(id):
				replacements[id] = []
			replacements[id].append(application)
	var entries := []
	for effect: EffectDefinition in ability.on_hit_effects:
		if effect == null:
			continue
		if replacements.has(effect.id):
			entries.append_array(replacements[effect.id])
			replacements[effect.id].clear()
		else:
			entries.append(effect)
	for application: EffectApplication in ability.effect_applications:
		if application != null and application.effect != null \
				and not replacements[application.effect.id].is_empty():
			entries.append(application)
	return entries


static func apply_on_hit(effects: Array, target: Node, physical_damage: float, total_damage: float,
		source: Node, context: Dictionary, rng: RandomNumberGenerator, base_physical_damage := 0.0,
		forced_bleed := false) -> bool:
	if not is_instance_valid(target) or not target.has_method("receive_combat_effect"):
		return false
	var caster_level := 1
	if is_instance_valid(source) and source.has_method("combat_ability_level"):
		caster_level = maxi(1, int(source.combat_ability_level()))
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
		var effect := application.effect if application != null else entry as EffectDefinition
		if effect == null:
			continue
		var duration := application.resolved_duration() if application != null else effect.duration
		var minimum_level := application.resolved_minimum_level() if application != null else effect.minimum_on_hit_level()
		if duration <= 0.0 or caster_level < minimum_level:
			continue
		if application != null and not _matches_conditions(application, target, physical_damage, total_damage):
			continue
		var chance := application.resolved_chance() if application != null else effect.chance
		var strength := application.strength_multiplier if application != null else 1.0
		if effect is BleedEffectDefinition:
			chance += granted_bleed_chance
			granted_bleed_chance = 0.0
			if _apply_bleed(effect, chance, base_physical_damage, bleed_damage_bonus, target, source,
					context, rng, duration, strength):
				applied = true
			continue
		if effect.requires_physical_hit() and physical_damage <= 0.0:
			continue
		var hit_damage := physical_damage if effect.requires_physical_hit() else total_damage
		var potency := effect.on_hit_potency(hit_damage)
		if not is_equal_approx(duration, effect.duration) and effect is DamageOverTimeEffectDefinition:
			potency = effect.potency_over_duration(hit_damage, duration)
		potency *= strength
		if (not effect.damage_type.is_empty() and potency <= 0.0) or not _roll_chance(chance, rng):
			continue
		var preset := _scaled_preset(effect, strength)
		if not is_same(effect, preset):
			potency = preset.on_hit_potency(hit_damage)
		var effect_context := context
		if not effect.damage_type.is_empty():
			effect_context = context.merged({"potency_includes_level_gap": true}, true)
		if target.receive_combat_effect(preset, duration, potency, source, effect_context):
			applied = true
	if granted_bleed_chance > 0.0 and _apply_bleed(DefaultBleed, granted_bleed_chance, base_physical_damage,
			bleed_damage_bonus, target, source, context, rng):
		applied = true
	return applied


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
	if application.strength_multiplier <= 0.0 or (application.physical_only and physical_damage <= 0.0) \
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
