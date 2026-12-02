@tool
extends RefCounted
## Categories point to the same resources the game reads when it starts.

const BobStyle := preload("res://data/equipment/weapon_bob_style.gd")
const HitShake := preload("res://data/presentation/weapon_hit_shake.gd")
const MeleeContact := preload("res://data/combat/melee_contact.gd")
const GEAR := "res://shared/catalogs/equipment/gear_records.tres"
const ITEM_NAMES := "res://shared/catalogs/equipment/item_name_records.tres"
const INVENTORY_ITEM_STYLE := "res://shared/ui/inventory/inventory_item_style.tres"
const AFFIXES := "res://shared/catalogs/equipment/affix_records.tres"
const LEGENDARIES := "res://shared/catalogs/equipment/legendary_records.tres"
const LOOT := "res://shared/catalogs/equipment/loot_records.tres"
const PLAYER := "res://shared/catalogs/campaign/player_progression_records.tres"
const ENEMIES := "res://shared/catalogs/combat/enemy_scaling.tres"
const COMBAT_LIFETIMES := "res://shared/catalogs/campaign/combat_lifetime_rules.tres"
const IMPACT_FEEDBACK := "res://shared/catalogs/combat/impact_feedback.tres"
const STAMINA := "res://shared/catalogs/combat/stamina_rules.tres"
const TELEGRAPH_TIMING := "res://shared/combat/telegraphs/telegraph_rules.tres"
const ATTACK_TEMPO := "res://shared/catalogs/combat/attack_tempo.tres"
const WEAPON_DAMAGE := "res://shared/catalogs/equipment/player_weapon_balance.tres"
const MELEE_CONTACT := "res://shared/catalogs/combat/melee_contact.tres"
const WEAPON_HIT_SHAKE := "res://shared/equipment/weapon_hit_shake.tres"
const WEAPON_HIT_STOP := "res://shared/catalogs/combat/weapon_hit_stop.tres"
const DEFENSIVE_LEGENDARIES := "res://shared/catalogs/equipment/defensive_legendary_rules.tres"
const WEAPON_LEGENDARIES := "res://shared/catalogs/equipment/weapon_legendary_rules.tres"
const CASTER_LEGENDARIES := "res://shared/catalogs/combat/caster_legendary_rules.tres"
const SCREEN_BLOOD := "res://scenes/player/effects/camera/screen_blood_rules.tres"
const ENEMY_RARITY_STYLE := "res://shared/catalogs/encounters/enemy_rarity_style.tres"
const SOUND_CATALOGUE := "res://shared/audio/sound_catalogue.tres"
const WEAPON_MOTION := "res://shared/equipment/motion/default_weapon_motion.tres"
const WEAPON_BOB_STYLES := "res://shared/equipment/motion/styles"
const WEAPON_SCENES := "res://scenes/items/weapon_families"
const PLAYER_SCENE := "res://scenes/player/player.tscn"
const ENEMY_SCENES := "res://scenes/enemies"
const EFFECTS := "res://shared/combat/effects"
const ABILITIES := "res://shared/combat/abilities"
const CARDS := "res://scenes/items/cards/definitions"

const LEGENDARY_EFFECTS := {
	"latchknife": {"name": "Latchknife", "path": WEAPON_LEGENDARIES, "prefix": "latch_"},
	"stillstone": {"name": "Stillstone", "path": WEAPON_LEGENDARIES, "prefix": "stillstone_"},
	"gravegate": {"name": "Gravegate", "path": WEAPON_LEGENDARIES, "prefix": "gravegate_"},
	"unmatched_pair": {"name": "The Unmatched Pair", "path": WEAPON_LEGENDARIES, "prefix": "pair_"},
	"counterweight_gate": {"name": "Counterweight Gate", "path": DEFENSIVE_LEGENDARIES, "prefix": "counterweight_"},
	"still_bell": {"name": "Crown of the Still Bell", "path": DEFENSIVE_LEGENDARIES, "prefix": "still_bell_"},
	"stonewake_spurs": {"name": "Stonewake Spurs", "path": DEFENSIVE_LEGENDARIES, "prefix": "stonewake_"},
	"buttress_hands": {"name": "Hands of the Buttress", "path": DEFENSIVE_LEGENDARIES, "prefix": "buttress_"},
	"rime_that_rings": {"name": "Rime That Rings", "path": CASTER_LEGENDARIES, "prefix": "rime_"},
	"tithe_of_sparks": {"name": "Tithe of Sparks", "path": CASTER_LEGENDARIES, "prefix": "tithe_"},
	"soul_hunger": {"name": "Soul Hunger", "path": ATTACK_TEMPO, "prefix": "soul_hunger_"},
}

const GROUPS := [
	{"id": "enemies", "name": "Enemies", "categories": [
		{"name": "Enemy scenes and stats", "label": "Enemies", "aliases": ["Enemy scenes"],
			"description": "Enemy health, defenses, movement, ability references, and ragdoll setup by archetype.",
			"directory": ENEMY_SCENES, "scenes": true, "nested": true},
		{"name": "Corpse lifetime", "aliases": ["Combat lifetimes"],
			"description": "How long a fallen enemy remains in the world and can be raised.",
			"path": COMBAT_LIFETIMES, "fields": [&"corpse_lifetime_seconds"], "typed_fields": true},
		{"name": "Enemy knockback", "label": "Enemy knockback",
			"description": "How surviving enemies slide after a charged blunt hit.",
			"path": IMPACT_FEEDBACK, "typed_fields": true, "fields": [&"blunt_live_minimum_life_share",
				&"blunt_live_full_life_share", &"one_handed_live_push", &"two_handed_live_push", &"enemy_push_reuse"]},
	]},
	{"id": "abilities", "name": "Abilities", "categories": [
		{"name": "Abilities", "label": "Abilities",
			"description": "Player and enemy moves with linked Magic Effects, delivery, and presentation.",
			"directory": ABILITIES, "class_name": "AbilityDefinition", "creatable": true},
		{"name": "Projectiles", "label": "Projectiles", "route_id": "ability.projectiles",
			"description": "Reusable projectile scenes, flight visuals, tint, and presentation.",
			"directory": ABILITIES, "class_name": "AbilityProjectile"},
		{"name": "Deliveries", "label": "Deliveries", "route_id": "ability.deliveries",
			"description": "Shared delivery definitions with their editable geometry, timing, and linked assets.",
			"directory": ABILITIES, "class_name": "AbilityDelivery"},
		{"name": "Presentation presets", "label": "Presentation presets", "route_id": "ability.presentation",
			"description": "Shared phase sound and visual choices linked by abilities.",
			"directory": ABILITIES, "class_name": "AbilityPresentation"},
		{"name": "Floor warning timing", "label": "Floor warnings",
			"description": "Player escape time and timing limits for ground warnings.",
			"path": TELEGRAPH_TIMING},
	]},
	{"id": "effects", "name": "Effects", "categories": [
		{"name": "Effects", "label": "Magic Effects", "aliases": ["Status effects"],
			"description": "Reusable gameplay effects referenced by abilities and cards.",
			"directory": EFFECTS, "class_name": "EffectDefinition", "creatable": true},
		{"name": "Legendary effects", "route_id": "effect.legendary",
			"description": "Tunable gameplay perks granted by legendary items.", "legendary_effects": true},
	]},
	{"id": "cards", "name": "Cards", "categories": [
		{"name": "Card definitions", "label": "Cards",
			"description": "Collectible cards with linked Magic Effects and reward eligibility.",
			"directory": CARDS, "class_name": "CardDefinition", "creatable": true},
	]},
	{"id": "items", "name": "Items", "categories": [
		{"name": "Gear bases", "label": "Base items",
			"description": "Base item names, level requirements, and starting stats.",
			"path": GEAR, "field": &"bases"},
		{"name": "Item families", "label": "Item families",
			"description": "Shared equipment slots and footprints for item families.",
			"path": GEAR, "field": &"types"},
		{"name": "Base footprints", "label": "Base item footprints",
			"description": "Inventory size overrides for individual gear bases.",
			"path": GEAR, "field": &"base_footprints"},
		{"name": "Legendary items", "label": "Legendary items",
			"description": "Legendary bases, stat ranges, weights, and equipped effects.",
			"path": LEGENDARIES, "field": &"legendaries"},
		{"name": "Prefixes", "label": "Prefix affixes",
			"description": "Allowed slots, weights, and base stat rolls for prefixes.",
			"path": AFFIXES, "field": &"prefixes"},
		{"name": "Suffixes", "label": "Suffix affixes",
			"description": "Allowed slots, weights, and base stat rolls for suffixes.",
			"path": AFFIXES, "field": &"suffixes"},
		{"name": "Crafting materials", "label": "Crafting materials",
			"description": "Ingredient names and the level at which they enter random reward pools.",
			"path": AFFIXES, "field": &"materials"},
		{"name": "Crafting recipes", "label": "Crafting recipes",
			"description": "Crafted affixes and their material costs.",
			"path": AFFIXES, "field": &"recipes"},
		{"name": "Rare name prefixes", "label": "Rare name prefixes",
			"description": "Word pools used to generate display names for rare items.",
			"path": ITEM_NAMES, "field": &"rare_prefixes"},
		{"name": "Rare name suffixes", "label": "Rare name suffixes",
			"description": "Word pools that supply the final part of generated rare item names.",
			"path": ITEM_NAMES, "field": &"rare_suffixes"},
	]},
	{"id": "weapons", "name": "Weapons", "categories": [
		{"name": "Weapon scenes and animations", "label": "Weapons",
			"description": "Player weapon families and their combat tuning, animation, impacts, motion, and gear.",
			"directory": WEAPON_SCENES, "scenes": true, "nested": true},
		{"name": "Attack tempo", "route_id": "player.weapon_tempo", "aliases": ["Attack timing", ATTACK_TEMPO],
			"description": "Maximum effective rate for player attacks and abilities after speed modifiers combine.",
			"path": ATTACK_TEMPO, "fields": [&"maximum_effective_rate"], "typed_fields": true},
		{"name": "Shared melee contact rules", "label": "Melee rules",
			"description": "Contact angles, downcut targeting, refuge sweep size, and cleave power and mass.",
			"path": MELEE_CONTACT, "exclude_fields": [&"families"]},
		{"name": "Weapon bob styles", "label": "Motion presets", "aliases": ["Motion styles"],
			"description": "Reusable first-person movement presets assigned to weapon families.",
			"directory": WEAPON_BOB_STYLES, "class_name": "WeaponBobStyle"},
	]},
	{"id": "player", "name": "Player", "categories": [
		{"name": "Player Life by level", "label": "Life by level",
			"description": "Maximum Life before gear bonuses, interpolated between character level milestones.",
			"path": PLAYER, "fields": [&"life_by_level"]},
		{"name": "Player attributes", "label": "Attributes",
			"description": "Benefits from Strength, Dexterity, and Intelligence, including attribute-based ability damage.",
			"path": PLAYER, "typed_fields": true, "fields": [&"damage_per_point", &"stamina_per_strength",
				&"critical_chance_per_dexterity", &"mana_per_intelligence"]},
		{"name": "Player experience", "label": "Experience",
			"description": "XP needed for each level and the XP budget awarded for enemy kills.",
			"path": PLAYER, "typed_fields": true, "fields": [&"base_xp_cost", &"xp_cost_per_level",
				&"base_expected_enemies", &"max_expected_enemies", &"kill_xp_share", &"kill_rarity_xp", &"trivial_level_gap"]},
		{"name": "Player movement and charge", "label": "Movement & charge",
			"nav_label": "Move & charge",
			"description": "Player movement speeds and the shared attack input and charge settings.",
			"path": PLAYER_SCENE, "scene": true},
		{"name": "Stamina and guard", "label": "Stamina & guard",
			"description": "Stamina, blocking costs, guard breaks, and recovery.",
			"path": STAMINA},
		{"name": "Player knockback", "label": "Player knockback",
			"description": "How the player is pushed by heavy enemy hits, including starting speed and recovery.",
			"path": IMPACT_FEEDBACK, "typed_fields": true, "fields": [&"player_push_deceleration",
				&"maximum_player_push_speed", &"player_push_reuse"]},
	]},
	{"id": "scaling", "name": "Scaling", "categories": [
		{"name": "Enemy scaling", "label": "Enemy scaling",
			"description": "Enemy Life, damage, speed, attack timing, and projectile scaling by level.",
			"path": ENEMIES},
		{"name": "Level disparity", "label": "Level disparity",
			"description": "Incoming and outgoing damage changes when an enemy outlevels the player.",
			"path": PLAYER, "typed_fields": true, "fields": [&"grace_levels", &"outgoing_per_level", &"standard_outgoing_levels",
				&"overmatched_outgoing_per_level", &"minimum_outgoing", &"incoming_per_level", &"maximum_incoming_bonus"]},
		{"name": "Item power", "label": "Item power by level",
			"description": "Attack and defense scaling points by item level.",
			"path": GEAR, "fields": [&"power_by_level"]},
		{"name": "Affix tiers", "label": "Affix tiers",
			"description": "Minimum item levels and stat roll multipliers for each tier.",
			"path": AFFIXES, "field": &"tier_levels", "tier": true},
		{"name": "Body resistance", "label": "Body resistance",
			"description": "How the size of an enemy scales its reaction to impacts.",
			"path": IMPACT_FEEDBACK, "fields": [&"reference_radius", &"reference_height", &"volume_exponent"], "typed_fields": true},
	]},
	{"id": "loot", "name": "Loot & merchants", "categories": [
		{"name": "Item rarity tables", "label": "Gear rarity",
			"description": "Rarity floors and upgrade odds by reward source.",
			"path": LOOT, "field": &"item_profiles"},
		{"name": "Card drop chances", "label": "Card drop odds",
			"description": "Chance for each enemy rarity to yield an eligible card in the card reward table.",
			"path": LOOT, "field": &"card_chances"},
		{"name": "Card rarity weights", "label": "Card rarity weights",
			"description": "Relative card rarity weights for eligible drops.",
			"path": LOOT, "field": &"card_weights"},
		{"name": "Legendary card eligibility",
			"description": "The independent eligibility roll for legendary cards.",
			"path": LOOT, "fields": [&"legendary_card_eligibility"]},
		{"name": "Hub merchant stock and prices", "label": "Hub merchant stock",
			"nav_label": "Hub merchant",
			"description": "The stock upgrade level, rarity, level cap, and level-based prices.",
			"path": LOOT, "fields": [&"vendor_upgrade_level", &"vendor_rare_chance", &"vendor_max_depth", &"vendor_price_per_depth"]},
	]},
	{"id": "presentation", "name": "Presentation", "categories": [
		{"name": "Inventory item appearance", "label": "Inventory appearance",
			"description": "Inventory slot colors, outlines, item highlights, and placement feedback.",
			"path": INVENTORY_ITEM_STYLE},
		{"name": "Camera blood", "label": "Camera blood",
			"description": "Camera blood amounts and decay for qualifying hits.",
			"path": SCREEN_BLOOD},
		{"name": "Enemy rarity edge color", "label": "Enemy rarity outlines",
			"description": "Outline colors and presentation for enemy rarity.",
			"path": ENEMY_RARITY_STYLE},
	]},
	{"id": "training", "name": "Training Ground", "categories": [
		{"name": "Weapon trace overlay", "label": "Weapon trace overlay",
			"description": "How long the debug melee collision boxes stay visible during a Training Ground session.",
			"path": COMBAT_LIFETIMES, "fields": [&"player_trace_seconds"], "typed_fields": true},
	]},
	{"id": "simulators", "name": "Simulators", "categories": [
		{"name": "Simulators", "route_id": "workspace.simulators", "simulators": true,
			"description": "Test progression, damage, and rewards without changing project data."},
	]},
	{"id": "audio", "name": "Audio", "categories": [
		{"name": "Sound catalogue", "label": "Sound catalogue",
			"description": "Game sound cues, their clips, and the volume and pitch applied at playback.",
			"path": SOUND_CATALOGUE},
	]},
]

static func category_label(category: Dictionary) -> String:
	return category.get("label", category.get("name", ""))


static func category_id(category: Dictionary) -> String:
	if category.has("route_id"):
		return category.route_id
	var source: String = category.get("path", category.get("directory", ""))
	var field := String(category.get("field", ""))
	var fields: Array = category.get("fields", [])
	if not fields.is_empty():
		field = String(fields[0])
	return source if field.is_empty() else "%s#%s" % [source, field]


static func matches_category(category: Dictionary, query: String) -> bool:
	if query.is_empty():
		return false
	if query == category_id(category):
		return true
	var names: Array = [category.get("name", ""), category_label(category), category.get("nav_label", "")]
	names.append_array(category.get("aliases", []))
	for name: String in names:
		if query.nocasecmp_to(name) == 0:
			return true
	return false


static func weapon_hit_shake_source(scene_path: String) -> String:
	if HitShake.has_weapon(weapon_family(scene_path)):
		return WEAPON_HIT_SHAKE
	return ""


static func weapon_family(scene_path: String) -> String:
	var family := scene_path.get_file().get_basename()
	return family if scene_path == _scene_path(WEAPON_SCENES, family) and _player_weapon(family) else ""


static func weapon_tabs(scene_path: String) -> PackedStringArray:
	var family := weapon_family(scene_path)
	if family.is_empty():
		return []
	var tabs := PackedStringArray(["Combat", "Attack timing", "Hit feedback", "Hit stop", "Lethal impact", "Motion"])
	if family != "unarmed":
		tabs.append("Base items")
	tabs.append("Model")
	return tabs


static func weapon_tab_source(scene_path: String, tab: String) -> String:
	var family := weapon_family(scene_path)
	if family.is_empty():
		return ""
	match tab:
		"Combat": return MELEE_CONTACT if StringName(family) in MeleeContact.WEAPONS else ""
		"Hit feedback": return weapon_hit_shake_source(scene_path)
		"Hit stop": return WEAPON_HIT_STOP
		"Lethal impact": return IMPACT_FEEDBACK
		"Motion": return WEAPON_MOTION
		"Base items": return GEAR
	return ""


static func _player_weapon(family: String) -> bool:
	return family == "staff" or StringName(family) in MeleeContact.WEAPONS


static func describe_records(category: Dictionary, resource: Resource) -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	if category.get("simulators", false):
		return [
			{"name": "Scaling Simulator", "id": "scaling", "key": "scaling",
				"simulator": "res://addons/rpg_workbench/workbench_scaling_simulator.tscn",
				"help": "Compare Life and damage for the player and one or more enemies as levels and scaling rules change."},
			{"name": "Combat Simulator", "id": "combat", "key": "combat",
				"simulator": "res://addons/rpg_workbench/workbench_combat_simulator.tscn",
				"help": "Test damage, mitigation, and timed effects using authored abilities or custom damage."},
			{"name": "Loot Simulator", "id": "loot", "key": "loot",
				"simulator": "res://addons/rpg_workbench/workbench_loot_simulator.tscn",
				"help": "Roll reproducible samples from the game's reward tables and compare the results."},
		]
	if category.get("legendary_effects", false):
		for id: String in LEGENDARY_EFFECTS:
			var effect: Dictionary = LEGENDARY_EFFECTS[id]
			rows.append({"name": effect.name, "id": id, "key": id, "path": effect.path,
				"effect_prefix": effect.prefix})
		rows.sort_custom(_name_precedes)
		return rows
	if category.get("scene", false):
		return [{"name": category.name, "id": "", "path": category.path, "scene": true}]
	if category.has("directory"):
		if category.get("scenes", false):
			if category.directory == ENEMY_SCENES:
				_collect_enemy_scenes(ENEMY_SCENES, rows)
			elif category.directory == WEAPON_SCENES:
				var gear := ResourceLoader.load(GEAR)
				for folder: String in DirAccess.get_directories_at(WEAPON_SCENES):
					var path := _scene_path(WEAPON_SCENES, folder)
					if not _player_weapon(folder) or not ResourceLoader.exists(path, "PackedScene"):
						continue
					var family: Dictionary = gear.types.get(folder, {}) if gear != null else {}
					rows.append({"name": str(family.get("name", folder.capitalize())), "id": folder,
						"path": path, "scene": true})
			else:
				for folder: String in DirAccess.get_directories_at(category.directory):
					var path := _scene_path(category.directory, folder)
					if ResourceLoader.exists(path, "PackedScene"):
						rows.append({"name": folder.capitalize(), "id": folder, "path": path, "scene": true})
			rows.sort_custom(_name_precedes)
			return rows
		var paths: Array[String]
		match category.class_name:
			"AbilityDefinition", "AbilityDelivery", "AbilityProjectile", "AbilityPresentation":
				paths = ability_paths()
			"EffectDefinition":
				paths = effect_paths()
			_:
				paths = _tres_paths([String(category.directory)])
		for path: String in paths:
			var entry := ResourceLoader.load(path) as Resource
			if entry == null or not _has_script_class(entry, category.class_name):
				continue
			if entry is BobStyle:
				var name := entry.resource_name if not entry.resource_name.is_empty() else path.get_file().get_basename().capitalize()
				rows.append({"name": name, "id": path.get_file().get_basename(), "path": path})
			elif entry is AbilityProjectile or entry is AbilityPresentation:
				var id := path.get_file().get_basename()
				rows.append({"name": entry.display_name if not entry.display_name.is_empty() else id.capitalize(),
					"id": id, "path": path})
			elif entry is AbilityDelivery:
				var id := path.get_file().get_basename()
				rows.append({"name": entry.resource_name if not entry.resource_name.is_empty() else id.capitalize(),
					"id": id, "path": path})
			else:
				rows.append({"name": str(entry.display_name), "id": str(entry.id), "path": path})
		_disambiguate_names(rows)
		rows.sort_custom(_name_precedes)
		return rows
	if resource == null:
		return rows
	var field: StringName = category.get("field", &"")
	if field.is_empty():
		return [{"name": category.name, "id": category.get("id", "")}]
	var entries: Variant = resource.get(field)
	if entries is Array:
		for index in entries.size():
			var value: Variant = entries[index]
			var name: String
			var id: String
			if category.get("tier", false):
				name = "Tier %d" % (entries.size() - index)
				id = "Level %d+" % value
			elif value is Vector2 or value is Vector3:
				name = "Level %d" % int(value.x)
				id = "Level point %d" % (index + 1)
			elif value is Dictionary:
				id = str(value.get("id", index))
				name = str(value.get("name", id.capitalize()))
			else:
				id = str(index)
				name = str(value)
			rows.append({"name": name, "id": id, "key": index})
	elif entries is Dictionary:
		for key: String in entries:
			var value: Variant = entries[key]
			var name := str(value.get("name", key.capitalize())) if value is Dictionary else key.capitalize()
			rows.append({"name": name, "id": key, "key": key})
	return rows


static func legendary_effect_fields(resource: Resource, prefix: String) -> Array:
	var fields: Array = []
	if resource != null:
		for property: Dictionary in resource.get_property_list():
			if String(property.name).begins_with(prefix) and (int(property.usage) & PROPERTY_USAGE_EDITOR) != 0:
				fields.append(StringName(property.name))
	return fields



static func _collect_enemy_scenes(directory: String, rows: Array[Dictionary]) -> void:
	var legacy_name := directory.get_file() + ".tscn" if directory.get_base_dir() == ENEMY_SCENES else ""
	for filename: String in DirAccess.get_files_at(directory):
		if filename != legacy_name and not filename.ends_with("_enemy.tscn"):
			continue
		var path := directory.path_join(filename)
		if not ResourceLoader.exists(path, "PackedScene"):
			continue
		var slug := filename.get_basename().trim_suffix("_enemy")
		var identity := _enemy_identity(path, slug)
		var row := {"name": identity.get("name", slug.capitalize()), "id": slug, "path": path, "scene": true}
		if identity.has("archetype_id"):
			row["archetype_id"] = identity.archetype_id
		rows.append(row)
	for folder: String in DirAccess.get_directories_at(directory):
		_collect_enemy_scenes(directory.path_join(folder), rows)


static func _enemy_identity(path: String, slug: String) -> Dictionary:
	# Read just the authored script constants. The runtime registry executes the
	# enemy scripts, and opening their models is more work than a record list needs.
	var directory := path.get_base_dir()
	for dependency: String in ResourceLoader.get_dependencies(path):
		var source := dependency.get_slice("::", dependency.get_slice_count("::") - 1)
		if source.get_extension() != "gd" or source.get_base_dir() != directory:
			continue
		var script := load(source) as Script
		if script == null:
			continue
		var definition: Dictionary = script.get_script_constant_map().get("DEFINITION", {})
		if definition.has("name") and definition.has("id"):
			return {"name": definition.name, "archetype_id": definition.id}
		var base := script.get_base_script()
		if base == null:
			continue
		var base_definition: Dictionary = base.get_script_constant_map().get("DEFINITION", {})
		var base_slug := base.resource_path.get_base_dir().get_file() + "_"
		if base_definition.has("name") and slug.begins_with(base_slug):
			return {"name": "%s (%s)" % [base_definition.name, slug.trim_prefix(base_slug).capitalize()]}
	return {}


static func _name_precedes(left: Dictionary, right: Dictionary) -> bool:
	var by_name := String(left.name).naturalnocasecmp_to(right.name)
	return String(left.path) < String(right.path) if by_name == 0 else by_name < 0


static func _disambiguate_names(rows: Array[Dictionary]) -> void:
	var counts := {}
	for row: Dictionary in rows:
		var key := String(row.name).to_lower()
		counts[key] = int(counts.get(key, 0)) + 1
	for row: Dictionary in rows:
		if int(counts[String(row.name).to_lower()]) > 1:
			var source := String(row.path).get_file().get_basename().capitalize()
			if String(row.name).nocasecmp_to(source) == 0:
				source = "Shared preset"
			row.name = "%s · %s" % [row.name, source]


static func ability_paths() -> Array[String]:
	return _combat_resource_paths(["AbilityDefinition", "AbilityDelivery", "AbilityProjectile", "AbilityPresentation"])


static func related_records(path: String) -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	var references: Dictionary[String, bool] = {}
	var paths := _combat_resource_paths(["AbilityDefinition", "CardDefinition"])
	for source: String in paths:
		if source == path or not _depends_on(source, path, references):
			continue
		var record := ResourceLoader.load(source)
		var category := "Cards" if record is CardDefinition else "Abilities"
		var name := String(record.get("display_name"))
		rows.append({"name": name if not name.is_empty() else source.get_file().get_basename().capitalize(),
			"path": source, "category": category})
	rows.sort_custom(_name_precedes)
	return rows


static func dependent_ability_paths(path: String) -> Array[String]:
	var paths: Array[String] = []
	var references: Dictionary[String, bool] = {}
	for ability_path: String in _combat_resource_paths(["AbilityDefinition"]):
		if _depends_on(ability_path, path, references):
			paths.append(ability_path)
	return paths


static func _depends_on(source: String, target: String, visited: Dictionary[String, bool]) -> bool:
	if source == target:
		return true
	if visited.has(source):
		return visited[source]
	visited[source] = false
	for dependency: String in ResourceLoader.get_dependencies(source):
		var path := dependency.get_slice("::", dependency.get_slice_count("::") - 1)
		if not path.is_empty() and (path == target or (path.get_extension() in ["tres", "res"]
				and _depends_on(path, target, visited))):
			visited[source] = true
			return true
	return false


static func effect_paths() -> Array[String]:
	return _combat_resource_paths(["EffectDefinition"])


static func _scene_path(root: String, slug: String) -> String:
	return root.path_join(slug).path_join(slug + ".tscn")


static func _combat_resource_paths(class_names: PackedStringArray) -> Array[String]:
	var roots: Array[String] = ["res://shared/combat", ENEMY_SCENES, PLAYER_SCENE.get_base_dir(), "res://scenes/items"]
	var paths: Array[String] = []
	for path: String in _tres_paths(roots):
		var entry := ResourceLoader.load(path) as Resource
		if entry != null and _matches_script_classes(entry, class_names):
			paths.append(path)
	return paths


static func _tres_paths(roots: Array[String]) -> Array[String]:
	var paths: Array[String] = []
	for root: String in roots:
		_collect_tres(root, paths)
	paths.sort_custom(func(left: String, right: String) -> bool:
		var left_name := left.get_file()
		var right_name := right.get_file()
		return left < right if left_name == right_name else left_name < right_name)
	return paths


static func _collect_tres(directory: String, paths: Array[String]) -> void:
	if not DirAccess.dir_exists_absolute(directory):
		return
	for filename: String in DirAccess.get_files_at(directory):
		if filename.get_extension() in ["tres", "res"]:
			paths.append(directory.path_join(filename))
	for folder: String in DirAccess.get_directories_at(directory):
		_collect_tres(directory.path_join(folder), paths)


static func _has_script_class(entry: Resource, wanted: String) -> bool:
	return _matches_script_classes(entry, [wanted])


static func _matches_script_classes(entry: Resource, class_names: PackedStringArray) -> bool:
	var script := entry.get_script() as Script
	while script != null:
		if String(script.get_global_name()) in class_names:
			return true
		script = script.get_base_script()
	return false

