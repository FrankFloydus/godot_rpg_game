@tool
class_name AbilityImpactAction
extends Resource
## A child action performed at the world-space point of a confirmed projectile contact.

enum Kind { AREA_BURST, DELAYED_HAZARD }

const EFFECT_ARCHETYPES := [EffectDefinition.Archetype.DAMAGE, EffectDefinition.Archetype.STATUS]

## Name shown in Workbench when this record is reused by multiple deliveries.
@export var display_name := ""
## Area Burst resolves immediately. A Delayed Hazard marks the floor, then damages the area once per tick.
@export var kind: Kind = Kind.AREA_BURST:
	set(value):
		kind = value
		notify_property_list_changed()
		emit_changed()
## Radius of the impact in meters. Hazards affect targets on their marked floor.
@export_range(0.10, 30.0, 0.01, "suffix:m") var radius := 1.5
## Include the actor already struck by the projectile. Disable to limit the action to nearby targets.
@export var include_direct_target := true
## Solid map geometry must leave a clear path between the action and each affected target.
@export var require_line_of_sight := true
## Damage paid once per burst or hazard tick, followed by Status applications for that hit.
@export var effects: Array[EffectApplication] = []

@export_group("Hazard")
## Seconds during which the floor is marked before the first hazard tick.
@export_range(0.0, 10.0, 0.01, "suffix:s") var warning_seconds := 0.8
## Seconds the hazard remains active after the warning. A duration of zero still resolves the first tick.
@export_range(0.0, 30.0, 0.01, "suffix:s") var hazard_duration := 3.0
## Seconds between damage ticks after the hazard starts.
@export_range(0.10, 10.0, 0.01, "suffix:s") var tick_interval := 1.0

@export_group("Presentation")
## Optional spatial sound and visual played when the hazard marks its position. This slot controls when the cue plays.
@export var warning_presentation: AbilityCue
## Optional spatial sound and visual played on each burst or hazard tick. This slot controls when the cue plays.
@export var impact_presentation: AbilityCue

# Legacy impact resources retain the old scale and inherited element when they have no Damage rows.
@export_storage var uses_effect_items := false
@export_storage var damage_multiplier := 0.5
@export_storage var damage_type := ""


func _validate_property(property: Dictionary) -> void:
	if kind == Kind.AREA_BURST and property.name in [&"warning_seconds", &"hazard_duration", &"tick_interval", &"warning_presentation"]:
		property.usage &= ~PROPERTY_USAGE_EDITOR


func damage_amount(primary_damage: float) -> float:
	var total := 0.0
	var typed := uses_effect_items
	for application in effects:
		if application != null and application.effect != null \
				and application.effect.archetype == EffectDefinition.Archetype.DAMAGE:
			typed = true
			total += application.resolved_damage(primary_damage)
	return total if typed else primary_damage * damage_multiplier


func primary_damage_type(fallback: String) -> String:
	for application in effects:
		if application != null and application.effect != null \
				and application.effect.archetype == EffectDefinition.Archetype.DAMAGE:
			return application.effect.damage_type
	return damage_type if not uses_effect_items and not damage_type.is_empty() else fallback


func has_status_effects() -> bool:
	for application in effects:
		if application != null and application.effect != null \
				and application.effect.archetype == EffectDefinition.Archetype.STATUS:
			return true
	return false


func validation_error() -> String:
	if not is_finite(radius) or radius <= 0.0:
		return "Impact action radius must be positive."
	if kind == Kind.DELAYED_HAZARD and (not is_finite(warning_seconds) or warning_seconds < 0.0 \
			or not is_finite(hazard_duration) or hazard_duration < 0.0 \
			or not is_finite(tick_interval) or tick_interval < 0.10):
		return "Hazard timing must be nonnegative and the tick interval must be at least 0.1 s."
	var authored_damage_type := ""
	for index in effects.size():
		var application := effects[index]
		if application == null:
			return "Assign a Magic Effect to impact Effect Item %d." % (index + 1)
		var error := application.validation_error()
		if not error.is_empty():
			return "Effect Item %d. %s" % [index + 1, error]
		var archetype := application.effect.archetype
		if archetype not in EFFECT_ARCHETYPES:
			return "Effect Item %d. Impacts support Damage and Status." % (index + 1)
		if archetype != EffectDefinition.Archetype.DAMAGE:
			continue
		if application.area > 0.0 or application.duration > 0.0 or application.has_hit_conditions():
			return "Effect Item %d. Impact Damage uses the action's area and timing and applies without hit conditions." % (index + 1)
		if application.weapon_damage_multiplier > 0.0 or application.lethal_impact != null:
			return "Effect Item %d. Impact Damage uses the triggering hit, with no separate weapon scale or lethal profile." % (index + 1)
		var current_type := application.effect.damage_type
		if not authored_damage_type.is_empty() and current_type != authored_damage_type:
			return "An impact action's Damage effect items must use one damage type."
		authored_damage_type = current_type
	if authored_damage_type.is_empty() and not uses_effect_items \
			and (not is_finite(damage_multiplier) or damage_multiplier < 0.0):
		return "Impact action damage multiplier cannot be negative."
	return ""
