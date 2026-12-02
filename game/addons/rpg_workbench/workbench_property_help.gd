@tool
extends RefCounted
## Workbench descriptions for authored properties, collection entries, and runtime dictionaries.

const CURVE_PROPERTIES := {
	"launch_velocity_curve": ["Decay progress (0–1)", "Forward speed multiplier (0–1)", "Shape the forward speed limit after the full-speed distance. One keeps the initial launch speed and zero removes its remaining forward contribution. The limit can only decrease. Applies to a blunt weapon overkill that launches the corpse."],
	"life_by_level": ["Enemy level", "Life multiplier", "Scale base enemy Life with level before the late-level bonus is applied."],
	"damage_by_level": ["Enemy level", "Damage multiplier", "Scale base enemy attack damage with level before the late-level bonus is applied."],
	"movement_bonus_by_level": ["Enemy level", "Speed bonus", "Add movement speed as enemies level up."],
	"attack_windup_by_level": ["Enemy level", "Windup multiplier", "Scale how much time enemies spend anticipating an attack."],
	"attack_recovery_by_level": ["Enemy level", "Recovery multiplier", "Scale how much time enemies spend recovering after an attack."],
	"projectile_speed_by_level": ["Enemy level", "Speed multiplier", "Scale the travel speed of hostile projectiles."],
	"projectile_lead_by_level": ["Enemy level", "Aim lead", "Control how much the enemy leads a moving target when firing."],
	"projectile_lead_limit_by_level": ["Enemy level", "Lead limit", "Limit how far the enemy can lead a moving target with a projectile."],
	"bob_walk_step": ["Step phase", "Bob weight", "Shape the first-person weapon motion through a walking step."],
	"bob_run_step": ["Step phase", "Bob weight", "Shape the first-person weapon motion through a running step."],
	"walk_step": ["Step phase", "Bob weight", "Shape the first-person weapon motion through a walking step."],
	"run_step": ["Step phase", "Bob weight", "Shape the first-person weapon motion through a running step."],
	"breath_curve": ["Breathing phase", "Breath weight", "Shape the first-person weapon motion through an idle breath."],
	"envelope": ["Motion phase", "Motion weight", "Shape the motion this layer contributes during its normalized phase."],
	"rotation_envelope": ["Motion phase", "Rotation weight", "Shape the rotation this layer contributes during its normalized phase."],
}

const PRESENTATION := {
	"icon": ["Texture2D", "Icon", "The texture used in the Bestiary, Combat Log, and status UI."],
	"hit_fx": ["PackedScene", "On-hit effect", "One-shot visual played at confirmed impact."],
	"on_applied_fx": ["PackedScene", "Application effect", "One-shot visual played when the status applies or refreshes."],
	"while_active_fx": ["PackedScene", "Active effect", "Looping scene that stays attached for the duration of the status."],
	"enemy_while_active_fx": ["PackedScene", "Enemy active effect", "Optional loop used on enemies in place of the shared active effect."],
	"on_end_fx": ["PackedScene", "End effect", "One-shot visual played when the status expires or is removed."],
}

const AbilitySchema := preload("res://addons/rpg_workbench/workbench_ability_schema.gd")

const LABELS := {
	"damage_per_point": "Damage per scaling attribute point",
	"stamina_per_strength": "Maximum Stamina per Strength",
	"critical_chance_per_dexterity": "Critical chance per Dexterity",
	"mana_per_intelligence": "Maximum Mana per Intelligence",
	"vendor_max_depth": "Stock level cap",
	"vendor_price_per_depth": "Price increase per stock level",
	"condition_power": "Condition strength", "condition_time": "Condition duration",
	"crit_chance": "Critical chance", "crit_multiplier": "Critical damage",
	"max_health": "Maximum Life", "max_mana": "Maximum Mana", "max_stamina": "Maximum Stamina",
	"brutal_kill_seconds": "Duration",
	"physical_dot_reduction": "Physical damage over time reduction", "summon_seconds": "Summon duration",
}
const FIELDS := {
	"available_rarities": "Choose each enemy rarity that gains this ability at spawn. Clearing every rarity disables the ability for this enemy.",
	"block_policy": "Inherit uses the delivery's usual block rule. Blockable allows shield guard and Unblockable bypasses it.",
	"block_stamina_cost": "Base Stamina per successful block, including each blocked pulse. Enter -1 for the standard block formula or 0 for a free block. A positive fixed cost is adjusted by the shield's guard efficiency.",
	"brutal_kill_seconds": "Seconds the game freezes for a confirmed head burst or severance with this weapon family. Enter -1 to inherit the ordinary Light or Charged kill duration, or 0 to disable the stop for Brutal Kills.",
	"id": "Stable record ID used by saved data and references.",
	"name": "Name shown in the inventory and item labels.",
	"type": "Item family. It determines the default footprint, icon, equipment fit, and combat behavior.",
	"slot": "Equipment slot this family can use.",
	"two_handed": "Occupies both hands while equipped and uses the two-handed combat rules.",
	"base_id": "Base item whose family, inventory footprint, and core behavior the legendary inherits.",
	"side": "Whether the affix occupies a prefix or suffix slot.",
	"slots": "Equipment slots allowed to roll this affix. Leave every slot clear to allow all slots.",
	"level": "Earliest item level at which this record becomes eligible.",
	"minimum_depth": "Minimum reward level for this card in the card reward table.",
	"rarity": "Card rarity used by enemy drop weights and card presentation.",
	"size": "Inventory footprint in cells. Width is horizontal and height is vertical.",
	"weight": "Relative weight among eligible options. A weight of zero excludes this record from the roll.",
	"minimum": "Guaranteed minimum rarity for gear from this source. Higher rarities can still roll.",
	"multiplier": "Multiplies the affix's base stat roll at this tier. A value of 1 keeps the base roll.",
	"legendary_card_eligibility": "Independent percent chance that each otherwise eligible legendary enters the card pool before rarity weights are rolled.",
	"vendor_upgrade_level": "Player level that unlocks the vendor's higher-level gear catalogue.",
	"vendor_rare_chance": "Percent chance a stock roll creates a rare item.",
	"vendor_max_depth": "Highest level used to calculate merchant stock levels and prices.",
	"vendor_price_per_depth": "Percentage of the base price added for each eligible level above 1, up to the stock level cap.",
	"drop_weight": "Relative weight among eligible legendaries after legendary rarity rolls. The default is 1 and the minimum is 0.0001.",
	"effect": "Special behavior granted by equipping this legendary. An empty effect grants only the item stats.",
	"affix_id": "Affix applied by the blacksmith when using this recipe.",
	"affix_tier": "Displayed tier for the legendary's exclusive stat lines. Tier 1 is strongest. The authored values and ranges below control the actual rolls.",
	"description": "Player-facing text explaining this record.",
	"art": "Illustration index used to select this card's image from its card art atlas.",
	"flat": "Flat damage added after multiplying average weapon damage.",
	"power": "Multiplies average weapon damage before the flat bonus. A value of 2 deals twice the average weapon damage plus that bonus.",
	"heal": "Percentage of maximum Life restored immediately when played.",
	"radius": "Distance in meters from the player within which this card can hit enemies. Solid world geometry can block a hit.",
	"corpse_launch_speed": "Initial whole-body speed in meters per second away from the caster when this card kills an enemy. Zero uses the ordinary defeat response.",
	"protection": "Percentage by which incoming damage decreases during the protection window.",
	"protection_time": "How many seconds the damage reduction lasts after playing the card.",
	"strike_bonus": "Percentage increase to damage while the card has empowered hits remaining.",
	"strike_time": "How many seconds the card waits for its empowered hits before they expire.",
	"strikes": "Maximum number of landed weapon attacks that can consume the card's bonus before it expires.",
	"timed_bonus": "Percentage increase to attack damage during the card's active window.",
	"timed_duration": "How many seconds the timed damage bonus lasts.",
	"element": "Damage element of the card's hit. It determines which enemy mitigation applies.",
	"condition": "Status effect applied to surviving targets struck by the card.",
	"condition_time": "Duration of the status applied by the card, in seconds before target adjustments.",
	"condition_power": "Potency of the status effect applied to a target. For Chill, a value of 0.5 means a 50% movement slow before target adjustments.",
	"stun_buildup": "Points added to the target's stun buildup on a qualifying damaging hit.",
	"stamina": "Restores the player's full Stamina immediately when enabled.",
	"summon_skeletons": "Spawns the Oathbound Three and replaces an existing active party of summoned skeletons.",
	"summon_seconds": "How many seconds the summoned Oathbound Three remain active.",
	"play_sound": "Sound cue played when the card is used. An empty cue uses the sound for its card effect.",
	"tier_levels": "Minimum eligible item level for each affix tier, from the weakest tier to Tier 1.",
	"tier_multipliers": "Stat-roll factor for each affix tier. Each factor corresponds to the minimum level at the same position.",
	"prefixes": "Prefix modifiers that can roll onto equipment. Each record controls its stats, eligible gear, and relative weight.",
	"suffixes": "Suffix modifiers that can roll onto equipment. Each record controls its stats, eligible gear, and relative weight.",
	"materials": "Crafting ingredients and the first reward level where each can appear.",
	"recipes": "Blacksmith recipes and the affixes and material costs they apply.",
	"types": "Equipment family definitions. They supply shared slot and inventory footprint defaults.",
	"base_footprints": "Size overrides for individual item bases, measured in horizontal and vertical inventory cells.",
	"bases": "Individual item bases and their starting stats, eligibility levels, and implicit effects.",
	"stats": "Values supplied by this record. Each stat keeps the unit and meaning shown on its own field.",
	"implicit": "Stats granted by this base item before affixes roll.",
	"stat_ranges": "Optional minimum and maximum rolls for exclusive legendary stats. An unset range uses the fixed value.",
	"legendaries": "Legendary item definitions, their base items, exclusive stats, equipped effects, and relative drop weights.",
	"card_chances": "Probability that an enemy of each rarity drops an eligible card. The game checks the rarity weights after this roll.",
	"card_weights": "Relative card rarity weights applied after a successful card drop roll.",
	"cards": "Card definitions and their healing, attacks, buffs, effects, and optional use sounds.",
	"overrides": "Saved camera kick profiles by weapon, contact, attack weight, and swing direction. Missing rows use the shared profile or the built-in values.",
}
const STATS := {
	"max_health": "Life points added to maximum Life.",
	"max_mana": "Mana points added to maximum Mana.",
	"max_stamina": "Stamina points added to maximum Stamina.",
	"armor": "Armour rating used to mitigate physical hits.",
	"ward": "Points added to maximum Ward. Available Ward absorbs damage before it reaches Life.",
	"damage_min": "Damage at the low end of the physical hit roll.",
	"damage_max": "Damage at the high end of the physical hit roll.",
	"attack_speed": "Attack speed bonus in percentage points. The effective attack rate also respects the Attack tempo cap.",
	"crit_chance": "Critical hit chance in percentage points.",
	"crit_multiplier": "Critical hit damage bonus in percentage points, added to the attack type's base critical multiplier.",
	"move_speed": "Movement speed bonus in percentage points.",
	"life_regen": "Life points regenerated per second.",
	"mana_regen": "Mana points regenerated per second.",
	"life_leech": "Percentage of damage dealt by eligible hits recovered as Life.",
	"life_on_kill": "Life points restored for a credited kill.",
	"mana_on_kill": "Mana points restored for a credited kill.",
	"dodge_chance": "Dodge chance in percentage points for eligible hits.",
	"cooldown_recovery": "Cooldown recovery speed bonus in percentage points. Higher recovery shortens ability cooldowns.",
	"loot_rarity": "Rarity bonus in percentage points applied to eligible gear rarity rolls.",
	"gold_find": "Percentage bonus to gold awarded from eligible loot.",
	"stun_power": "Percentage bonus to stun duration when this actor inflicts a stun.",
	"bleed_chance": "Use percentage points to set the chance for an eligible physical hit to apply a bleed.",
	"bleed_damage": "Percentage bonus to Bleed damage.",
	"damage_over_time": "Percentage bonus to damage dealt over time.",
	"physical_dot_reduction": "Percentage by which incoming physical damage over time is reduced.",
}
const MELEE_FIELDS := {
	"name": "Display name of this weapon family in the melee contact list.",
	"light": "Contact dimensions and cleave rules used for a light attack with this weapon family.",
	"heavy": "Contact dimensions and cleave rules used for a charged attack with this weapon family.",
	"reach_target": "Target distance from gameplay aim in meters. The actual sweep length depends on the weapon pose and the reach assist cap.",
	"reach_assist": "Maximum distance in meters added beyond the scaled animated trace span. Increase this when the sweep is already at its assist cap.",
	"width": "Full width of the enemy and prop sweep box in meters. The physical wall contact has a separate footprint.",
	"height": "Full height of the enemy and prop sweep box in meters.",
	"length_scale": "Multiplies the animated span before reach assistance is added.",
	"damage": "Mass budget for damage at reference attack power. A new enemy's damage checks the mass already spent before adding that enemy.",
	"stagger": "Mass budget for stagger at reference attack power. This can let a sweep stagger foes after it has spent its damage budget.",
	"slides_armor": "Allow a swing to continue through armor while its remaining contact budget permits.",
}
const ARCHETYPES := {"physical": "Physical", "fire": "Fire", "cold": "Cold",
	"lightning": "Lightning", "poison": "Poison"}
const BUILTIN_FIELDS := {
	"resource_name": "Name shown when this asset is selected or referenced from another record.",
	"resource_local_to_scene": "Give each instance of the owning scene its own copy of this resource.",
	"min_domain": "Lowest input coordinate that the curve evaluates.",
	"max_domain": "Highest input coordinate that the curve evaluates.",
	"min_value": "Lowest output value allowed on the curve's vertical axis.",
	"max_value": "Highest output value allowed on the curve's vertical axis.",
	"bake_resolution": "Number of samples used when gameplay reads this curve's baked approximation.",
}
const UNITS := {"s": "seconds", "m": "meters", "m/s": "meters per second",
	"%": "percentage points", "°": "degrees", "°/s": "degrees per second", "dB": "decibels"}

static var _script_docs := {}


static func property_label(key: String) -> String:
	return LABELS.get(key, key.get_slice("/", key.get_slice_count("/") - 1).capitalize())


static func field(key: String, scope: String, kind: StringName, source: Object = null) -> String:
	var root := scope.get_slice("/", 0)
	if root in ["execution_profile", "script_data"] or kind == &"ability":
		var barrage := source is AbilityDefinition and AbilitySchema.is_ground_barrage(source)
		return AbilitySchema.field_help(key, barrage)
	if kind.is_empty():
		var contextual := _collection_help(key, scope)
		if not contextual.is_empty():
			return contextual
	match kind:
		&"families":
			return MELEE_FIELDS.get(key, "Saved %s for this weapon profile." % property_label(key).to_lower())
		&"base_footprints":
			return "Overrides this item's family footprint. Width and height are measured in inventory cells."
		&"power_by_level":
			return "This level's attack and defense scaling factors. A factor of 1 preserves the base value. Intermediate item levels interpolate between points."
		&"life_by_level":
			return "Base maximum Life by character level. Between authored points, Life is interpolated."
		&"rare_prefixes":
			return "Possible opening words when the game names a rare %s item. Each nonempty line is one candidate." % key.replace("_", " ")
		&"rare_suffixes":
			return "Possible final words when the game names a rare %s item. Each nonempty line is one candidate." % key.replace("_", " ")
		&"card_chances":
			return "Percent chance an enemy of this rarity rolls an eligible card. Card availability and rarity weights are checked after this roll."
		&"card_weights":
			return "Relative weight of %s cards among cards eligible for this enemy's drop. Zero excludes this rarity." % key
		&"item_profiles":
			if key in ["legendary", "rare", "magic"]:
				return "Base percent chance to roll %s gear from this source. Item level and Loot Rarity modify this chance." % key
		&"tier_levels":
			if key == "level":
				return "Earliest item level eligible for this affix tier. Tier 1 is strongest."
		&"materials":
			if key == "level":
				return "First reward level where this material enters random reward pools. Enemy-assigned material drops use their own roll."
	var section := scope.get_file()
	if section == "materials":
		return "Number of units of this material consumed when crafting the recipe."
	if section in ["stats", "implicit", "stat_ranges"]:
		return _stat_help(key, section)
	if key == "name" and kind == &"cards":
		return "Name shown on the card and in the Combat Log."
	if key == "level" and kind == &"recipes":
		return "Earliest item level at which this recipe can be applied."
	var specific: String = FIELDS.get(key, "")
	if not specific.is_empty():
		return specific
	if source != null:
		return for_property(source, key)
	return "Saved %s value for this record." % property_label(key).to_lower()


static func _collection_help(key: String, scope: String) -> String:
	var title := property_label(key)
	var context := scope.get_slice("/", 0)
	var source_rarity := scope.get_slice("/", 1).capitalize()
	match context:
		"base_footprints":
			return "Overrides the %s base footprint. Width and height are measured in inventory cells." % title
		"types":
			if scope == context:
				return "Shared equipment category, slot, and inventory footprint defaults for %s gear." % title
		"rare_prefixes", "rare_suffixes", "card_chances":
			return field(key, "", StringName(context))
		"cards":
			if scope == context:
				return "The %s card's reward eligibility, combat behavior, and presentation." % title
		"card_weights":
			if scope == context:
				return "Relative card rarity weights for cards dropped by %s enemies." % title
			return "Relative weight of %s cards after a %s enemy passes its card drop roll. Zero excludes this rarity." % [
				title, source_rarity]
		"item_profiles":
			if scope == context:
				return "The minimum gear rarity and upgrade chances when %s enemies drop gear." % title
			return field(key, "", &"item_profiles")
		"kill_rarity_xp":
			return "Multiplies the base experience from defeating a %s enemy. A factor of 1 keeps the base award." % title
	return ""


static func for_property(object: Object, key: String, hint_string := "", info: Dictionary = {}) -> String:
	var entry := info
	if entry.is_empty() and object != null:
		for property: Dictionary in object.get_property_list():
			if property.name == key:
				entry = property
				break
	var help := _authored_help(object.get_script() as Script, key) if object != null else ""
	if help.is_empty():
		help = FIELDS.get(key, "")
	if help.is_empty():
		help = BUILTIN_FIELDS.get(key, "")
	if help.is_empty():
		help = _typed_help(object, key, entry)
	if hint_string.is_empty():
		hint_string = entry.get("hint_string", "")
	if entry.get("hint") == PROPERTY_HINT_RANGE:
		var range_help := _range_help(hint_string)
		if not range_help.is_empty():
			help += "\n" + range_help
	return help


static func _typed_help(object: Object, key: String, entry: Dictionary) -> String:
	var label := property_label(key)
	var owner := _source_label(object)
	match int(entry.get("type", TYPE_NIL)):
		TYPE_OBJECT:
			return "Asset assigned to %s in %s. Other records may reference the same asset." % [label.to_lower(), owner]
		TYPE_ARRAY, TYPE_PACKED_STRING_ARRAY, TYPE_PACKED_INT32_ARRAY, TYPE_PACKED_INT64_ARRAY, TYPE_PACKED_FLOAT32_ARRAY, TYPE_PACKED_FLOAT64_ARRAY:
			return "Ordered entries used for %s in %s." % [label.to_lower(), owner]
		TYPE_DICTIONARY:
			return "Keyed settings for %s in %s." % [label.to_lower(), owner]
		TYPE_COLOR:
			return "Color and opacity used for %s in %s." % [label.to_lower(), owner]
		TYPE_BOOL:
			return "Whether %s is enabled in %s." % [label.to_lower(), owner]
		_:
			return "%s for this %s." % [label, owner]


static func _stat_help(key: String, scope: String) -> String:
	var help: String = STATS.get(key, "")
	var attribute := key.get_slice("_", 0)
	if help.is_empty() and attribute in ARCHETYPES:
		if key.ends_with("_damage"):
			help = "Flat %s damage added to compatible hits." % ARCHETYPES[attribute]
		elif key.ends_with("_resist"):
			help = "Resistance to %s damage in percentage points." % ARCHETYPES[attribute]
	if help.is_empty():
		help = "%s applied by this record." % property_label(key)
	if scope == "implicit":
		help += " This is granted by the base item before affixes roll."
	return help


static func _source_label(object: Object) -> String:
	if object == null:
		return "record"
	var script := object.get_script() as Script
	if script != null and not script.resource_path.is_empty():
		return script.resource_path.get_file().get_basename().replace("_", " ")
	return object.get_class()


static func _authored_help(script: Script, key: String) -> String:
	while script != null:
		if script is GDScript:
			var docs := _read_script_docs(script)
			if docs.has(key):
				return docs[key]
		script = script.get_base_script()
	return ""


static func _read_script_docs(script: GDScript) -> Dictionary:
	var source := script.source_code
	var source_hash := source.hash()
	var cached: Array = _script_docs.get(script.resource_path, [])
	if not cached.is_empty() and cached[0] == source_hash:
		return cached[1]
	var comments := PackedStringArray()
	var docs := {}
	var declaration := RegEx.create_from_string("\\bvar\\s+([A-Za-z_][A-Za-z0-9_]*)\\b")
	var annotation_continues := false
	for raw: String in source.split("\n"):
		var line := raw.strip_edges()
		if line.begins_with("##"):
			comments.append(line.substr(2).strip_edges())
		elif line.begins_with("@export") or annotation_continues:
			var found := declaration.search(line)
			if found != null and not comments.is_empty():
				docs[found.get_string(1)] = " ".join(comments).replace("[code]", "").replace("[/code]", "")
				comments.clear()
			elif line.begins_with("@export_group") or line.begins_with("@export_subgroup") or line.begins_with("@export_category"):
				comments.clear()
			annotation_continues = not comments.is_empty()
		else:
			comments.clear()
			annotation_continues = false
	if not script.resource_path.is_empty():
		_script_docs[script.resource_path] = [source_hash, docs]
	return docs


static func _range_help(hint_string: String) -> String:
	var limits := hint_string.split(",", false)
	if limits.size() < 2:
		return ""
	var unit := ""
	for token: String in limits:
		if token.begins_with("suffix:"):
			var suffix := token.trim_prefix("suffix:")
			unit = " " + UNITS.get(suffix, suffix)
		elif token == "degrees" or token == "radians_as_degrees":
			unit = " degrees"
	if "or_greater" in limits and "or_less" in limits:
		return "Editor slider spans %s to %s%s. Typed values can extend beyond it." % [limits[0], limits[1], unit]
	if "or_greater" in limits:
		return "Editor minimum is %s%s. The slider ends at %s%s and accepts higher typed values." % [limits[0], unit, limits[1], unit]
	if "or_less" in limits:
		return "Editor maximum is %s%s. The slider starts at %s%s and accepts lower typed values." % [limits[1], unit, limits[0], unit]
	return "Editor range is %s to %s%s." % [limits[0], limits[1], unit]
