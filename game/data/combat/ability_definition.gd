@tool
class_name AbilityDefinition
extends Resource
## Authored combat data shared by everyone who equips this ability.

enum CastMode { AUTOMATIC, INSTANT, WINDUP, CHANNEL }
enum BlockPolicy { INHERIT, BLOCKABLE, UNBLOCKABLE }

const EFFECT_ARCHETYPES := [
	EffectDefinition.Archetype.DAMAGE,
	EffectDefinition.Archetype.STATUS,
	EffectDefinition.Archetype.STUN_BUILDUP,
]

## Stable, unique ability ID. Abilities with the same ID share a cooldown on a single caster.
@export var id: StringName
## Name shown in the Bestiary, feedback, and Combat Log.
@export var display_name: String
## Optional texture for the Bestiary. Leave empty to use the built-in art selected by Icon Key.
@export var icon: Texture2D
## Built-in Bestiary art key, such as [code]cut[/code], [code]slam[/code], or [code]cobweb[/code].
@export var icon_key: String
## Player-facing explanation of the move. The Bestiary and Combat Log include this text in tooltips.
@export_multiline var description: String

@export_group("Effects")
## Ordered Effect Items. Link reusable Magic Effects and set magnitude, duration, and context for this ability.
@export var effect_applications: Array[EffectApplication] = []

@export_group("Activation")
## Mana spent when the ability commits. Zero makes the move free.
@export_range(0.0, 100.0, 0.1, "or_greater", "suffix:Mana") var mana_cost := 0.0
## Seconds from commit until this caster can use the ability again. Each caster tracks its own timer.
@export_range(0.0, 60.0, 0.01, "or_greater", "suffix:s") var cooldown := 0.0

@export_group("Execution")
## Instant releases on commitment. Windup uses the authored startup. Channel keeps control until the delivery ends.
## Automatic preserves existing motion and execution rules.
@export var cast_mode: CastMode = CastMode.AUTOMATIC
## Defines how the move reaches its target. Open it for timing, geometry, and linked projectile or barrage assets.
@export var delivery: AbilityDelivery
## Primary attribute that scales this ability's base damage. Weapon moves can inherit their weapon's attribute.
@export_enum("default", "strength", "dexterity", "intelligence") var scaling_attribute := "default"
## Base seconds from enemy cast start to release. Playback follows this interval without changing
## the animation's poses. Floor warnings extend it when needed to leave enough time to walk clear.
## Weapon attacks use their AnimationPlayer markers and the Attack tempo settings in Weapons & Player.
@export_range(0.0, 20.0, 0.01, "or_greater", "suffix:s") var windup := 0.0
## Base seconds spent recovering after the attack resolves. The caster cannot start the next
## attack during this window. This can overlap the cooldown. Weapon attacks use their clip timing.
@export_range(0.0, 20.0, 0.01, "or_greater", "suffix:s") var recovery := 0.0

@export_group("Block")
## Inherit uses the delivery's usual block rule. Blockable allows the player's shield or weapon guard.
## Unblockable bypasses the player's guard.
@export var block_policy: BlockPolicy = BlockPolicy.INHERIT
## Base Stamina spent per successful block, including each blocked pulse. Enter -1 for the standard block formula.
## Enter 0 for a free block. A positive fixed cost is adjusted by the equipped shield's guard efficiency.
@export_range(-1.0, 100.0, 0.01, "or_greater", "suffix:Stamina") var block_stamina_cost := -1.0

@export_group("Stun")
## Protects this ability's active cast and release against stun on both players and enemies.
@export var uninterruptible := false

@export_group("Impact")
## Initial horizontal push speed when this ability lands a damaging hit on the player.
## Leave at zero for ordinary attacks. A block prevents the push.
@export_range(0.0, 10.0, 0.1, "suffix:m/s") var knockback_speed := 0.0
## Optional corpse launch and severance profile when this ability kills an enemy.
## Leave empty to inherit the actual weapon or the standard defeat response.
@export var lethal_impact: LethalImpactProfile

@export_group("Presentation")
## Shared sounds and visuals assigned to the events this ability emits.
@export var presentation: AbilityPresentation
## Local cue choices for this ability. Each slot can inherit, replace, or suppress the shared cue.
@export var presentation_overrides: Array[AbilityCue] = []
## Optional one-shot visual for a confirmed hit.
@export var hit_fx: PackedScene

# Older ability resources and dynamically created abilities still read these values.
@export_storage var uses_effect_items := false
@export_storage var damage_type: String
@export_storage var damage_multiplier := 1.0
@export_storage var stun_buildup := 0.0
@export_storage var on_hit_effects: Array[EffectDefinition] = []
@export_storage var action_key: String
@export_storage var execution_profile: Dictionary = {}


func cast_windup_seconds() -> float:
	return 0.0 if cast_mode == CastMode.INSTANT else windup


func is_blockable(default_value: bool) -> bool:
	match block_policy:
		BlockPolicy.BLOCKABLE:
			return true
		BlockPolicy.UNBLOCKABLE:
			return false
	return default_value


func effect_entries() -> Array[EffectApplication]:
	if on_hit_effects.is_empty():
		return effect_applications.duplicate()
	var replacements: Dictionary[StringName, Array] = {}
	for item in effect_applications:
		if item != null and item.effect != null:
			if not replacements.has(item.effect.id):
				replacements[item.effect.id] = []
			replacements[item.effect.id].append(item)
	var entries: Array[EffectApplication] = []
	for effect in on_hit_effects:
		if effect == null:
			continue
		if replacements.has(effect.id):
			entries.append_array(replacements[effect.id])
			replacements[effect.id].clear()
		else:
			var inherited := EffectApplication.new()
			inherited.effect = effect
			entries.append(inherited)
	for item in effect_applications:
		if item != null and item.effect != null and not replacements[item.effect.id].is_empty():
			entries.append(item)
	return entries


func has_effect_archetype(archetype: EffectDefinition.Archetype) -> bool:
	for item in effect_applications:
		if item != null and item.effect != null and item.effect.archetype == archetype:
			return true
	return false


func primary_damage_type(fallback := "physical") -> String:
	for item in effect_applications:
		if item != null and item.effect != null and item.effect.archetype == EffectDefinition.Archetype.DAMAGE:
			return item.effect.damage_type
	return damage_type if not damage_type.is_empty() and not uses_effect_items else fallback


func damage_amount(caster_base: float, weapon_base := -1.0) -> float:
	if not uses_effect_items and not has_effect_archetype(EffectDefinition.Archetype.DAMAGE):
		var legacy_base := caster_base if weapon_base < 0.0 else weapon_base
		return legacy_base * damage_multiplier
	var total := 0.0
	for item in effect_applications:
		if item != null and item.effect != null and item.effect.archetype == EffectDefinition.Archetype.DAMAGE:
			total += item.resolved_damage(caster_base, maxf(0.0, weapon_base))
	return total


func damage_multiplier_for(weapon := false) -> float:
	if not uses_effect_items and not has_effect_archetype(EffectDefinition.Archetype.DAMAGE):
		return damage_multiplier
	var total := 0.0
	for item in effect_applications:
		if item != null and item.effect != null and item.effect.archetype == EffectDefinition.Archetype.DAMAGE:
			total += item.weapon_damage_multiplier if weapon else item.caster_damage_multiplier
	return total


func resolved_stun_buildup() -> float:
	if not uses_effect_items and not has_effect_archetype(EffectDefinition.Archetype.STUN_BUILDUP):
		return stun_buildup
	var total := 0.0
	for item in effect_applications:
		if item != null and item.effect != null and item.effect.archetype == EffectDefinition.Archetype.STUN_BUILDUP:
			total += item.resolved_magnitude()
	return total


func runtime_profile() -> Dictionary:
	var profile := execution_profile.duplicate(true)
	if delivery != null:
		delivery.apply_to_profile(profile)
	profile["windup"] = cast_windup_seconds()
	profile["recovery"] = recovery
	var weapon_delivery := action_key in ["weapon_melee", "weapon_staff"] or (delivery != null
		and delivery.kind in [AbilityDelivery.Kind.WEAPON_MELEE, AbilityDelivery.Kind.WEAPON_STAFF])
	profile["damage"] = damage_multiplier_for(weapon_delivery)
	profile["cooldown"] = cooldown
	return profile


func delivery_kind() -> AbilityDelivery.Kind:
	if delivery != null and delivery.kind != AbilityDelivery.Kind.AUTO:
		return delivery.kind
	match action_key:
		"weapon_melee":
			return AbilityDelivery.Kind.WEAPON_MELEE
		"weapon_staff":
			return AbilityDelivery.Kind.WEAPON_STAFF
		"cobweb":
			return AbilityDelivery.Kind.COBWEB
		"cocoon":
			return AbilityDelivery.Kind.COCOON
		"thornback_guard":
			return AbilityDelivery.Kind.THORNBACK_GUARD
		"ossuary_shield_guard":
			return AbilityDelivery.Kind.GUARD
		"ossuary_magus_meteor":
			return AbilityDelivery.Kind.GROUND_BARRAGE
	match String(runtime_profile().get("shape", "")):
		"arc":
			return AbilityDelivery.Kind.MELEE_SWEEP
		"ray":
			return AbilityDelivery.Kind.PROJECTILE
		"disc", "ring":
			return AbilityDelivery.Kind.AREA
		"lane":
			return AbilityDelivery.Kind.DASH
	return AbilityDelivery.Kind.CUSTOM


func validation_error() -> String:
	if block_policy not in BlockPolicy.values():
		return "Choose a valid block policy."
	if not is_finite(block_stamina_cost) or (block_stamina_cost < 0.0 and block_stamina_cost != -1.0):
		return "Block Stamina Cost must be -1 for standard cost, or zero or greater."
	if delivery != null and cast_mode == CastMode.CHANNEL and delivery.kind not in [
		AbilityDelivery.Kind.AUTO, AbilityDelivery.Kind.GROUND_BARRAGE, AbilityDelivery.Kind.CUSTOM,
		AbilityDelivery.Kind.TARGET_BEAM,
	]:
		return "Select a delivery that supports channeling."
	if lethal_impact != null:
		var error := lethal_impact.validation_error()
		if not error.is_empty():
			return "Lethal Impact. " + error
	for inherited in on_hit_effects:
		if inherited != null and inherited.archetype != EffectDefinition.Archetype.STATUS:
			return "An existing on-hit link requires a Status Magic Effect."
	var authored_damage_type := ""
	for index in effect_applications.size():
		var application := effect_applications[index]
		if application == null:
			return "Assign a record to effect application %d." % (index + 1)
		var error := application.validation_error()
		if not error.is_empty():
			return "Effect Item %d. %s" % [index + 1, error]
		var archetype := application.effect.archetype
		if archetype not in EFFECT_ARCHETYPES:
			return "Effect Item %d. Abilities support Damage, Status, and Stun Buildup." % (index + 1)
		if archetype != EffectDefinition.Archetype.STATUS:
			if application.area > 0.0:
				return "Effect Item %d. The ability's Delivery sets its area." % (index + 1)
			if application.duration > 0.0:
				return "Effect Item %d. The ability's Delivery sets its duration." % (index + 1)
			if application.has_hit_conditions():
				return "Effect Item %d. Primary damage and stun rows apply without hit conditions." % (index + 1)
		if archetype == EffectDefinition.Archetype.DAMAGE:
			var current_type := application.effect.damage_type
			if not authored_damage_type.is_empty() and current_type != authored_damage_type:
				return "An ability's Damage effect items must use one damage type."
			authored_damage_type = current_type
	return delivery.validation_error() if delivery != null else ""


func roll_follow_up_delay(_rng: RandomNumberGenerator) -> float:
	return -1.0


func combat_details() -> Dictionary:
	return {"id": id, "name": display_name, "description": description, "definition": self}
