@tool
class_name EffectApplication
extends Resource
## Applies a shared effect with settings specific to this ability.

enum TargetCondition { ALWAYS, HAS_EFFECT, MISSING_EFFECT }

## Shared status definition. The application's overrides belong to the owning ability.
@export var effect: EffectDefinition
## Use Apply Chance below in place of the shared preset's chance.
@export var override_chance := false
## Percent chance after target and damage requirements are met. Gear can still add its own Bleed chance.
@export_range(0.0, 100.0, 0.5, "suffix:%") var chance := 100.0
## Duration in seconds for this ability's application. Zero inherits the shared preset's duration.
@export_range(0.0, 60.0, 0.01, "or_greater", "suffix:s") var duration := 0.0
## Scale the preset's strength, such as damage over time or Chill's movement slow.
## One uses the preset. Zero skips the application.
@export_range(0.0, 10.0, 0.01, "or_greater", "suffix:x") var strength_multiplier := 1.0

@export_group("Conditions")
## Require at least this caster level and the referenced effect's own minimum level.
@export_range(1, 100, 1, "or_greater") var minimum_caster_level := 1
## Require a hit that dealt damage. Turn off to allow effects from traps or control-only hits.
@export var damaging_hit_only := false
## Require a hit with a Physical damage component.
@export var physical_only := false
## Require the target to have or be missing the linked Condition Effect when this entry is resolved.
@export var target_condition: TargetCondition = TargetCondition.ALWAYS
## Effect whose stable ID is checked against the target's active statuses.
@export var condition_effect: EffectDefinition

# Preserve fields from earlier EffectApplication resources when re-saving them.
@export_storage var percent_damage := 0.0
@export_storage var potency := 0.0


func resolved_chance() -> float:
	return chance if override_chance else effect.chance if effect != null else 0.0


func resolved_duration() -> float:
	return duration if duration > 0.0 else effect.duration if effect != null else 0.0


func resolved_minimum_level() -> int:
	return maxi(minimum_caster_level, effect.minimum_on_hit_level()) if effect != null else minimum_caster_level


func has_valid_condition() -> bool:
	if target_condition == TargetCondition.ALWAYS:
		return true
	return target_condition in [TargetCondition.HAS_EFFECT, TargetCondition.MISSING_EFFECT] \
		and condition_effect != null and not condition_effect.id.is_empty()


func validation_error() -> String:
	if effect == null or effect.id.is_empty():
		return "Choose a shared status effect with a stable ID."
	if not has_valid_condition():
		return "Choose the status effect used by this target condition."
	if override_chance and (not is_finite(chance) or chance < 0.0 or chance > 100.0):
		return "Apply Chance must be between 0 and 100 percent."
	if not is_finite(duration) or duration < 0.0:
		return "Duration must be zero to inherit or a positive number of seconds."
	if not is_finite(strength_multiplier) or strength_multiplier < 0.0:
		return "Strength Multiplier must be zero or a positive number."
	return ""
