@tool
class_name EffectDefinition
extends Resource
## Reusable Magic Effect behavior. Abilities and cards own the settings for each application.

enum StackingPolicy { REFRESH, KEEP_STRONGEST }
enum Archetype {
	STATUS,
	DAMAGE,
	RESTORE_LIFE,
	RESTORE_STAMINA,
	WEAPON_DAMAGE_BONUS,
	DAMAGE_REDUCTION,
	SUMMON_ACTORS,
	STUN_BUILDUP,
}

## Unique effect ID. Status applications with the same ID reapply the same status on a target.
@export var id: StringName
## Name shown in linked Effect Items, active statuses, and the Combat Log.
@export var display_name: String
## Optional Bestiary texture. Leave empty to use the built-in icon.
@export var icon: Texture2D
## Player-facing explanation for the Bestiary, ability tooltips, and cards.
@export_multiline var description: String
## Treat an active instance of this effect as a buff on the player's status row.
@export var beneficial := false
## Determines how the Effect Item's magnitude, area, and duration are interpreted.
@export var archetype: Archetype = Archetype.STATUS

@export_group("Behavior")
## Damage type of a direct hit or a periodic status tick. Leave empty for a non-damaging status.
@export var damage_type: String
## Scene instantiated by a Summon Actors row. Its Node3D root provides summon, is_active_for, and
## dismiss. The row sets the number of actors and their lifetime.
@export var summon_scene: PackedScene

@export_group("Status defaults")
## Default percent chance for an existing on-hit status. A linked Effect Item can override it.
@export_range(0.0, 100.0, 0.5, "suffix:%") var chance := 100.0
## Default status duration when an Effect Item inherits the preset's time.
@export_range(0.0, 60.0, 0.01, "or_greater", "suffix:s") var duration := 2.6
## Refresh replaces the active application's strength and duration. Keep Strongest preserves the
## current strength and timer against weaker applications. Equal or stronger ones replace it.
@export var stacking: StackingPolicy = StackingPolicy.REFRESH
## Seconds between damage ticks while the effect is active.
@export_range(0.01, 5.0, 0.01, "or_greater", "suffix:s") var tick_interval := 0.20

@export_group("Presentation")
## One-shot 3D scene played on the target when the status is successfully applied or refreshed.
@export var on_applied_fx: PackedScene
## Looping 3D scene attached to the target until the status ends. Refresh reuses the same scene instance.
@export var while_active_fx: PackedScene
## Optional enemy-only loop. Keeps combat particles outside the player's first-person camera.
@export var enemy_while_active_fx: PackedScene
## One-shot 3D scene played on the target when the status leaves its active slot.
@export var on_end_fx: PackedScene


func minimum_on_hit_level() -> int:
	return 1


func requires_physical_hit() -> bool:
	return false


func deals_periodic_damage() -> bool:
	return archetype == Archetype.STATUS and not damage_type.is_empty()


func on_hit_potency(_hit_damage: float) -> float:
	return 0.0


func replaces(current_potency: float, incoming_potency: float) -> bool:
	return stacking == StackingPolicy.REFRESH or incoming_potency >= current_potency


func tooltip_description() -> String:
	return description


func validation_error() -> String:
	if id.is_empty():
		return "Give this Magic Effect a stable ID."
	if archetype not in Archetype.values():
		return "Choose a valid Magic Effect archetype."
	if archetype == Archetype.DAMAGE and damage_type.strip_edges().is_empty():
		return "Choose the damage type for a Damage effect."
	if archetype == Archetype.SUMMON_ACTORS and summon_scene == null:
		return "Choose the actor scene for a Summon Actors effect."
	return ""


func legacy_definition() -> Dictionary:
	var result := {
		"name": display_name,
		"duration": duration,
		"damage_type": damage_type,
	}
	if not display_name.is_empty():
		result["bestiary"] = {"name": display_name, "tooltip": tooltip_description()}
	return result
