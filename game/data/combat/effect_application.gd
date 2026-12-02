@tool
class_name EffectApplication
extends Resource
## Effect Item. One use of a reusable Magic Effect in an ability, an impact action, or a card.

enum TargetCondition { ALWAYS, HAS_EFFECT, MISSING_EFFECT }

## Reusable Magic Effect that supplies the behavior and linked assets for this row.
@export var effect: EffectDefinition
## Strength interpreted by the linked effect. Damage is a flat point amount, resource restoration
## and bonuses are fractions, and summon magnitude is an actor count. -1 uses the preset for a status.
@export_range(-1.0, 200.0, 0.01, "or_greater") var magnitude := -1.0
## Effect lifetime in seconds. Zero inherits the preset for statuses and indicates no duration otherwise.
@export_range(0.0, 60.0, 0.01, "or_greater", "suffix:s") var duration := 0.0
## Radius in meters. Zero applies to the selected target without adding an area.
@export_range(0.0, 30.0, 0.05, "or_greater", "suffix:m") var area := 0.0
## Optional coefficient added to flat Damage. Melee uses rolled weapon damage, while cards and staff
## bolts use the weapon's average damage.
@export_range(0.0, 10.0, 0.01, "or_greater", "suffix:x") var weapon_damage_multiplier := 0.0
## Optional coefficient on the caster's base damage or the primary hit that triggered an impact.
## A Damage effect adds this to the flat magnitude.
@export_range(0.0, 10.0, 0.01, "or_greater", "suffix:x") var caster_damage_multiplier := 0.0
## Landed attacks a weapon damage bonus can affect. Zero keeps the bonus until its duration elapses.
@export_range(0, 20, 1, "or_greater") var charges := 0
## Optional corpse impulse or severance profile for a lethal Damage application.
@export var lethal_impact: LethalImpactProfile

@export_group("Conditions")
## Use Apply Chance below in place of the shared preset's chance.
@export var override_chance := false
## Percent chance after target and damage requirements are met. Gear can still add its own Bleed chance.
@export_range(0.0, 100.0, 0.5, "suffix:%") var chance := 100.0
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
@export_storage var strength_multiplier := 1.0
@export_storage var percent_damage := 0.0
@export_storage var potency := 0.0


func resolved_chance() -> float:
	return chance if override_chance else effect.chance if effect != null else 0.0


func resolved_duration() -> float:
	if duration == 0.0 and effect != null and effect.archetype == EffectDefinition.Archetype.STATUS:
		return effect.duration
	return duration


func has_explicit_magnitude() -> bool:
	return magnitude >= 0.0


func resolved_magnitude() -> float:
	if has_explicit_magnitude():
		return magnitude
	return strength_multiplier if effect != null and effect.archetype == EffectDefinition.Archetype.STATUS else 0.0


func resolved_damage(caster_base := 0.0, weapon_base := 0.0) -> float:
	return resolved_magnitude() + caster_base * caster_damage_multiplier + weapon_base * weapon_damage_multiplier


func resolved_minimum_level() -> int:
	return maxi(minimum_caster_level, effect.minimum_on_hit_level()) if effect != null else minimum_caster_level


func has_valid_condition() -> bool:
	if target_condition == TargetCondition.ALWAYS:
		return true
	return target_condition in [TargetCondition.HAS_EFFECT, TargetCondition.MISSING_EFFECT] \
		and condition_effect != null and condition_effect.archetype == EffectDefinition.Archetype.STATUS \
		and not condition_effect.id.is_empty()


func has_hit_conditions() -> bool:
	return minimum_caster_level != 1 or physical_only or damaging_hit_only \
		or target_condition != TargetCondition.ALWAYS or resolved_chance() != 100.0


func validation_error() -> String:
	if effect == null:
		return "Choose a reusable Magic Effect."
	var effect_error := effect.validation_error()
	if not effect_error.is_empty():
		return effect_error
	if not has_valid_condition():
		return "Choose the status effect used by this target condition."
	if override_chance and (not is_finite(chance) or chance < 0.0 or chance > 100.0):
		return "Apply Chance must be between 0 and 100 percent."
	if not is_finite(duration) or duration < 0.0:
		return "Duration must be zero or a positive number of seconds."
	if not is_finite(magnitude) or (magnitude < 0.0 and magnitude != -1.0):
		return "Magnitude must be -1 to inherit a status or zero or greater."
	if not has_explicit_magnitude() and effect.archetype != EffectDefinition.Archetype.STATUS:
		return "Set a magnitude for this Magic Effect."
	if not has_explicit_magnitude() and (not is_finite(strength_multiplier) or strength_multiplier < 0.0):
		return "The inherited status strength must be zero or greater."
	if not is_finite(area) or area < 0.0:
		return "Area must be zero or a positive number of meters."
	if not is_finite(weapon_damage_multiplier) or weapon_damage_multiplier < 0.0:
		return "Weapon Damage Multiplier must be zero or greater."
	if not is_finite(caster_damage_multiplier) or caster_damage_multiplier < 0.0:
		return "Caster Damage Multiplier must be zero or greater."
	if charges < 0:
		return "Charges must be zero or a positive count."
	if effect.archetype == EffectDefinition.Archetype.SUMMON_ACTORS:
		if magnitude < 1.0 or not is_equal_approx(magnitude, roundf(magnitude)):
			return "Summon magnitude must be a positive whole number of actors."
		if duration <= 0.0:
			return "Summon duration must be greater than zero."
	if effect.archetype == EffectDefinition.Archetype.DAMAGE_REDUCTION and magnitude > 1.0:
		return "Damage reduction must be a fraction from zero to one."
	return lethal_impact.validation_error() if lethal_impact != null else ""
