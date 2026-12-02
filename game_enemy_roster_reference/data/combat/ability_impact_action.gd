@tool
class_name AbilityImpactAction
extends Resource
## A child action performed at the world-space point of a confirmed projectile contact.

enum Kind { AREA_BURST, DELAYED_HAZARD }

## Name shown in Workbench when this record is reused by multiple deliveries.
@export var display_name := ""
## Area Burst resolves immediately. A Delayed Hazard marks the floor, then damages the area once per tick.
@export var kind: Kind = Kind.AREA_BURST:
	set(value):
		kind = value
		notify_property_list_changed()
		emit_changed()
## Radius of the damage area in meters. Hazards affect targets on their marked floor.
@export_range(0.10, 30.0, 0.01, "suffix:m") var radius := 1.5
## Fraction of the primary projectile's base damage applied by a burst or by each hazard tick.
@export_range(0.0, 10.0, 0.01, "or_greater", "suffix:x") var damage_multiplier := 0.5
## Damage element of this action. Leave empty to inherit the projectile's element.
@export var damage_type := ""
## Include the actor already struck by the projectile. Disable to limit the action to nearby targets.
@export var include_direct_target := true
## Solid map geometry must leave a clear path between the action and each affected target.
@export var require_line_of_sight := true
## Status applications rolled on contact. Each entry can require damage or allow a control-only hit.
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


func _validate_property(property: Dictionary) -> void:
	if kind == Kind.AREA_BURST and property.name in [&"warning_seconds", &"hazard_duration", &"tick_interval", &"warning_presentation"]:
		property.usage &= ~PROPERTY_USAGE_EDITOR


func validation_error() -> String:
	if not is_finite(radius) or radius <= 0.0:
		return "Impact action radius must be positive."
	if not is_finite(damage_multiplier) or damage_multiplier < 0.0:
		return "Impact action damage multiplier cannot be negative."
	if kind == Kind.DELAYED_HAZARD and (not is_finite(warning_seconds) or warning_seconds < 0.0 \
			or not is_finite(hazard_duration) or hazard_duration < 0.0 \
			or not is_finite(tick_interval) or tick_interval < 0.10):
		return "Hazard timing must be nonnegative and the tick interval must be at least 0.1 s."
	for application in effects:
		if application == null:
			return "Assign a status preset to each impact action application."
		var error := application.validation_error()
		if not error.is_empty():
			return error
	return ""
