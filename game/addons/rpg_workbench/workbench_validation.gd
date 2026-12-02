@tool
extends RefCounted
## Keeps workbench edits within the invariants required by the runtime tables.

const Catalog := preload("res://addons/rpg_workbench/workbench_catalog.gd")
const AbilitySchema := preload("res://addons/rpg_workbench/workbench_ability_schema.gd")
const AffixRecords := preload("res://shared/catalogs/equipment/affix_records.tres")
const MINIMUM_RARITIES := ["normal", "magic", "rare"]
const SLOTS := ["main_hand", "one_hand", "off_hand", "helm", "chest", "gloves", "boots", "belt", "ring", "amulet"]


static func check(path: String, resource: Resource, gear: Resource) -> String:
	match path:
		Catalog.GEAR: return _check_gear(resource)
		Catalog.AFFIXES: return _check_affixes(resource)
		Catalog.LEGENDARIES: return _check_legendaries(resource, gear)
		Catalog.LOOT: return _check_loot(resource)
		Catalog.PLAYER: return _check_player(resource)
		Catalog.WEAPON_HIT_SHAKE: return resource.validation_error()
		Catalog.WEAPON_HIT_STOP: return resource.validation_error()
		Catalog.MELEE_CONTACT: return resource.validation_error()
		Catalog.IMPACT_FEEDBACK: return resource.validation_error()
	if resource is LethalImpactProfile:
		return resource.validation_error()
	if resource is AbilityDefinition or resource is EffectDefinition or resource is CardDefinition:
		var previous := ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE) if ResourceLoader.exists(path) else null
		if previous != null and previous.id != resource.id:
			return "The record ID is used by existing references. Keep the original ID."
		if str(resource.display_name).strip_edges().is_empty():
			return "The record needs a display name."
		if resource is EffectDefinition:
			var error: String = resource.validation_error()
			if not error.is_empty() or not previous is EffectDefinition:
				return error
			if previous.archetype != resource.archetype or previous.damage_type != resource.damage_type \
					or previous.chance != resource.chance:
				return _check_effect_consumers(path, resource)
			return ""
		if resource is CardDefinition:
			return resource.validation_error()
		if resource is AbilityDefinition:
			var authoring_error := _check_ability_authoring(resource)
			if not authoring_error.is_empty():
				return authoring_error
			var profile: Dictionary = resource.runtime_profile()
			var shape := str(profile.get("shape", ""))
			var reach := float(profile.get("reach", 0.0))
			if resource.delivery == null and shape.is_empty() and previous is AbilityDefinition \
					and not String(previous.runtime_profile().get("shape", "")).is_empty():
				return "This attack needs a hit shape to be registered by its caster."
			if shape in ["arc", "disc", "ring", "lane"] and reach <= 0.0:
				return "The attack's hit reach must be greater than zero."
			if shape == "ring" and float(profile.get("inner_radius", 0.0)) >= reach:
				return "The ring's inner safe radius must be smaller than its hit reach."
			if shape == "lane" and float(profile.get("width", 0.0)) <= 0.0:
				return "The lane needs a positive half-width."
			if AbilitySchema.is_ground_barrage(resource):
				return _check_ground_barrage(profile)
	if resource is AbilityDelivery:
		var error := _check_delivery(resource)
		return error if not error.is_empty() else _check_delivery_consumers(path, resource)
	if resource is AbilityProjectile:
		var error: String = resource.validation_error()
		if error.is_empty() and resource.flight_cue != null:
			return _check_cue(resource.flight_cue)
		return error
	if resource is AbilityPresentation:
		return _check_cues(resource.cues)
	if resource is AbilityCue:
		return _check_cue(resource)
	if resource is AbilityImpactAction:
		return _check_impact_action(resource)
	if resource is EffectApplication:
		return resource.validation_error()
	if resource is EnemyRagdollProfile:
		return resource.validation_error()
	if resource is EnemyBoneDamageProfile:
		return resource.validation_error()
	if resource is EnemyAbilityBinding:
		return resource.validation_error()
	return ""


static func _check_ability_authoring(ability: AbilityDefinition) -> String:
	var error := ability.validation_error()
	if not error.is_empty():
		return error
	error = _check_cues(ability.presentation_overrides)
	if not error.is_empty():
		return error
	if ability.presentation != null:
		error = _check_cues(ability.presentation.cues)
		if not error.is_empty():
			return error
	if ability.delivery != null:
		return _check_delivery_cues(ability.delivery)
	return ""


static func _check_delivery(delivery: AbilityDelivery) -> String:
	var error := delivery.validation_error()
	if not error.is_empty():
		return error
	return _check_delivery_cues(delivery)


static func _check_delivery_consumers(path: String, delivery: AbilityDelivery) -> String:
	var problems := PackedStringArray()
	for ability_path: String in Catalog.dependent_ability_paths(path):
		# Validate against the saved owner. Its draft may never be published.
		var owner := ResourceLoader.load(ability_path, "", ResourceLoader.CACHE_MODE_IGNORE_DEEP) as AbilityDefinition
		if owner == null or owner.delivery == null or owner.delivery.resource_path != path:
			continue
		var prior_error := owner.validation_error()
		owner.delivery = delivery
		var error := owner.validation_error()
		if not error.is_empty() and error != prior_error:
			var owner_name := owner.display_name if not owner.display_name.is_empty() else ability_path.get_file()
			problems.append("%s · %s" % [owner_name, error])
	if problems.is_empty():
		return ""
	return "This delivery would invalidate a saved ability.\n%s\nKeep a compatible delivery or save a compatible cast mode or a separate delivery on the affected ability first." % "\n".join(problems)


static func _check_effect_consumers(path: String, effect: EffectDefinition) -> String:
	var problems := PackedStringArray()
	for reference in Catalog.related_records(path):
		var owner := ResourceLoader.load(reference.path, "", ResourceLoader.CACHE_MODE_IGNORE_DEEP)
		if owner is CardDefinition or owner is AbilityDefinition:
			_append_effect_problems(problems, reference.name, owner, owner.effect_applications, path, effect)
		if owner is AbilityDefinition:
			if effect.archetype != EffectDefinition.Archetype.STATUS:
				for inherited: EffectDefinition in owner.on_hit_effects:
					if inherited != null and inherited.resource_path == path \
							and inherited.archetype == EffectDefinition.Archetype.STATUS:
						problems.append("%s · An existing on-hit link requires a Status Magic Effect." % reference.name)
						break
			if owner.delivery != null:
				for index in owner.delivery.on_impact.size():
					var action: AbilityImpactAction = owner.delivery.on_impact[index]
					if action != null:
						var label := "%s · Impact %d" % [reference.name, index + 1]
						_append_effect_problems(problems, label, action, action.effects, path, effect)
	if problems.is_empty():
		return ""
	return "This Magic Effect would invalidate saved Effect Items.\n%s\nKeep a compatible setting or link a separate effect on the affected records first." % "\n".join(problems)


static func _append_effect_problems(problems: PackedStringArray, label: String, owner: Resource,
		items: Array[EffectApplication], path: String, effect: EffectDefinition) -> void:
	var previous_types: Dictionary[String, bool] = {}
	var proposed_types: Dictionary[String, bool] = {}
	for index in items.size():
		var original := items[index]
		if original == null:
			continue
		var use := original.effect != null and original.effect.resource_path == path
		var condition := original.condition_effect != null and original.condition_effect.resource_path == path
		var proposed := original
		if use or condition:
			proposed = original.duplicate(false) as EffectApplication
			if use:
				proposed.effect = effect
			if condition:
				proposed.condition_effect = effect
			var error := _effect_item_error(owner, proposed)
			if not error.is_empty() and error != _effect_item_error(owner, original):
				problems.append("%s · Effect Item %d. %s" % [label, index + 1, error])
		if owner is AbilityDefinition or owner is AbilityImpactAction:
			if original.effect != null and original.effect.archetype == EffectDefinition.Archetype.DAMAGE:
				previous_types[original.effect.damage_type] = true
			if proposed.effect != null and proposed.effect.archetype == EffectDefinition.Archetype.DAMAGE:
				proposed_types[proposed.effect.damage_type] = true
	if previous_types.size() <= 1 and proposed_types.size() > 1:
		var owner_type := "ability" if owner is AbilityDefinition else "impact action"
		problems.append("%s · An %s's Damage effect items must use one damage type." % [label, owner_type])


static func _effect_item_error(owner: Resource, item: EffectApplication) -> String:
	# Check the linked row with its owning schema. Unrelated errors in that record do not mask it.
	if owner is AbilityDefinition:
		var ability := AbilityDefinition.new()
		ability.effect_applications = [item]
		return ability.validation_error().trim_prefix("Effect Item 1. ")
	if owner is AbilityImpactAction:
		var impact := AbilityImpactAction.new()
		impact.effects = [item]
		return impact.validation_error().trim_prefix("Effect Item 1. ")
	return item.validation_error()


static func _check_delivery_cues(delivery: AbilityDelivery) -> String:
	if delivery.kind == AbilityDelivery.Kind.PROJECTILE and delivery.projectile != null \
			and delivery.projectile.flight_cue != null:
		var error := _check_cue(delivery.projectile.flight_cue)
		if not error.is_empty():
			return error
	if delivery.kind in AbilityDelivery.IMPACT_KINDS:
		for action in delivery.on_impact:
			if action == null:
				return "Assign a record to every impact action."
			var error := _check_impact_action(action)
			if not error.is_empty():
				return error
	return ""


static func _check_impact_action(action: AbilityImpactAction) -> String:
	var error := action.validation_error()
	if not error.is_empty():
		return error
	for cue: AbilityCue in [action.warning_presentation, action.impact_presentation]:
		if cue != null:
			error = _check_cue(cue)
			if not error.is_empty():
				return error
	return ""


static func _check_cues(cues: Array[AbilityCue]) -> String:
	var phases := {}
	for cue in cues:
		if cue == null:
			return "Assign a record to every cue."
		var error := _check_cue(cue)
		if not error.is_empty():
			return error
		if phases.has(cue.event):
			return "Only one cue entry is allowed for %s." % AbilityCue.label(cue.event)
		phases[cue.event] = true
	return ""


static func _check_cue(cue: AbilityCue) -> String:
	var phase := AbilityCue.label(cue.event)
	if cue.sound_mode == AbilityCue.Mode.OVERRIDE and cue.sound == null:
		return "%s sound needs a cue when its source is Override." % phase
	if cue.visual_mode == AbilityCue.Mode.OVERRIDE:
		if cue.visual == null:
			return "%s visual needs a scene when its source is Override." % phase
		if not _is_3d_visual(cue.visual):
			return "%s visual needs a Node3D scene." % phase
		if not is_finite(cue.visual_lifetime) or cue.visual_lifetime < 0.05:
			return "%s visual lifetime needs at least 0.05 seconds." % phase
	return ""


static func _is_3d_visual(scene: PackedScene) -> bool:
	var state := scene.get_state()
	while state != null and state.get_node_count() > 0:
		var root_type := state.get_node_type(0)
		if not root_type.is_empty():
			return root_type == &"Node3D" or ClassDB.is_parent_class(root_type, &"Node3D")
		state = state.get_base_scene_state()
	return false


static func _check_ground_barrage(profile: Dictionary) -> String:
	var count: Variant = profile.get("meteor_count")
	var interval: Variant = profile.get("meteor_interval")
	var warning: Variant = profile.get("impact_warning")
	var reach := float(profile.get("reach", 0.0))
	if profile.get("shape", "") != "disc":
		return "Ground Barrage needs a circle for each meteor impact."
	if not is_finite(reach) or reach < 0.10:
		return "Meteor impact radius must be at least 0.10 m."
	if not count is int or count < 1:
		return "Meteor count must be a whole number of at least 1."
	if not interval is float or not is_finite(interval) or interval < 0.10:
		return "Meteor interval must be at least 0.10 s."
	if not warning is float or not is_finite(warning) or warning < 0.05:
		return "Impact warning must be at least 0.05 s."
	if warning - interval > 0.000001:
		return "Impact warning cannot be longer than the meteor interval."
	return ""


static func _check_gear(value: Resource) -> String:
	for id: String in value.types:
		var family: Dictionary = value.types[id]
		if family.slot not in SLOTS or str(family.name).strip_edges().is_empty():
			return "Item family %s needs a name and a valid equipment slot." % id
		if not _valid_footprint(family.size):
			return "Item family %s needs a footprint that fits the inventory." % id
	for id: String in value.base_footprints:
		if not _valid_footprint(value.base_footprints[id]):
			return "Base footprint %s must fit the inventory." % id
	for base: Dictionary in value.bases:
		if str(base.name).strip_edges().is_empty() or base.type not in value.types or int(base.level) < 1:
			return "Base %s needs a name, a valid family, and a positive level." % base.id
		var stats: Dictionary = base.get("stats", {})
		if stats.has("damage_max") and float(stats.get("damage_min", 0)) > float(stats.damage_max):
			return "Minimum damage exceeds maximum damage on %s." % base.name
	var previous := 0.0
	for point: Vector3 in value.power_by_level:
		if point.x <= previous or point.y <= 0.0 or point.z <= 0.0:
			return "Item power levels must increase and both multipliers must stay positive."
		previous = point.x
	return ""


static func _check_affixes(value: Resource) -> String:
	var previous := 0
	for level: int in value.tier_levels:
		if level <= previous:
			return "Affix minimum levels must increase from the lowest tier to the highest tier."
		previous = level
	for scale: float in value.tier_multipliers:
		if not is_finite(scale) or scale <= 0.0:
			return "Affix tier multipliers must be positive."
	for pool: Array in [value.prefixes, value.suffixes]:
		for affix: Dictionary in pool:
			if str(affix.name).strip_edges().is_empty() or int(affix.weight) < 0:
				return "Affix %s needs a name and a nonnegative weight." % affix.id
			for slot: String in affix.get("slots", []):
				if slot not in SLOTS:
					return "%s uses an unknown slot: %s." % [affix.name, slot]
			for stat: String in affix.stats:
				var bounds: Array = affix.stats[stat]
				if float(bounds[0]) > float(bounds[1]):
					return "The %s minimum exceeds the maximum on %s." % [stat.capitalize(), affix.name]
	for recipe: Dictionary in value.recipes:
		var side := String(recipe.get("side", ""))
		var affix_id := String(recipe.get("affix_id", ""))
		if side not in ["prefix", "suffix"]:
			return "%s needs a prefix or suffix for its crafted affix." % recipe.name
		var pool: Array = value.prefixes if side == "prefix" else value.suffixes
		var matching := pool.any(func(affix: Dictionary) -> bool: return String(affix.id) == affix_id)
		if not matching:
			return "%s needs an affix from the selected %s pool." % [recipe.name, side]
	return ""


static func _check_legendaries(value: Resource, gear: Resource) -> String:
	var known := {}
	if gear != null:
		for base: Dictionary in gear.bases:
			known[base.id] = true
	for entry: Dictionary in value.legendaries:
		if not known.has(entry.base_id) or str(entry.name).strip_edges().is_empty() or int(entry.level) < 1:
			return "%s needs a valid base, a name, and a positive level." % entry.id
		var weight := float(entry.get("drop_weight", 1.0))
		if not is_finite(weight) or weight < 0.0001:
			return "%s needs a legendary drop weight of at least 0.0001." % entry.name
		var tier := int(entry.get("affix_tier", 4))
		if tier < 1 or tier > AffixRecords.tier_levels.size():
			return "%s needs an existing fixed stat tier." % entry.name
		var ranges: Dictionary = entry.get("stat_ranges", {})
		for stat: String in ranges:
			var bounds: Variant = ranges[stat]
			if not entry.stats.has(stat) or not bounds is Vector2 or not bounds.is_finite() or bounds.x > bounds.y:
				return "%s has an invalid roll range for %s." % [entry.name, stat.capitalize()]
	return ""


static func _check_loot(value: Resource) -> String:
	for source: String in value.item_profiles:
		var profile: Dictionary = value.item_profiles[source]
		var minimum := String(profile.get("minimum", "normal"))
		if minimum not in MINIMUM_RARITIES:
			return "%s has an unrecognized minimum rarity." % source.capitalize()
		var magic := float(profile.get("magic", 0.0))
		var rare := float(profile.get("rare", 0.0))
		if not _probability(magic) or not _probability(rare) or (minimum == "normal" and magic + rare > 1.000001):
			return "%s magic and rare probabilities share one roll and must total at most 100 percent." % source.capitalize()
		if not _probability(float(profile.get("legendary", 0.0))):
			return "%s legendary probability must be between 0 and 100 percent." % source.capitalize()
	for rarity: String in value.card_chances:
		if not _probability(float(value.card_chances[rarity])):
			return "%s card drop probability must be between 0 and 100 percent." % rarity.capitalize()
	return ""


static func _check_player(value: Resource) -> String:
	if value.life_by_level.is_empty():
		return "Player progression needs at least one Life point."
	var previous := 0.0
	for point: Vector2 in value.life_by_level:
		if point.x <= previous or point.y <= 0.0:
			return "Player Life curve levels must increase and Life must stay positive."
		previous = point.x
	if value.max_expected_enemies < value.base_expected_enemies:
		return "Maximum expected enemy count must be at least the baseline count."
	return ""


static func _valid_footprint(value: Vector2i) -> bool:
	return value.x >= 1 and value.x <= 12 and value.y >= 1 and value.y <= 6


static func _probability(value: float) -> bool:
	return is_finite(value) and value >= 0.0 and value <= 1.0

