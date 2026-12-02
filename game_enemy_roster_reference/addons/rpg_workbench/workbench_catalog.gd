@tool
extends RefCounted
## Categories point to the same resources the game reads when it starts.

const BobStyle := preload("res://data/equipment/weapon_bob_style.gd")
const HitShake := preload("res://data/presentation/weapon_hit_shake.gd")
const GEAR := "res://shared/catalogs/equipment/gear_records.tres"
const ITEM_NAMES := "res://shared/catalogs/equipment/item_name_records.tres"
const INVENTORY_ITEM_STYLE := "res://shared/ui/inventory/inventory_item_style.tres"
const AFFIXES := "res://shared/catalogs/equipment/affix_records.tres"
const LEGENDARIES := "res://shared/catalogs/equipment/legendary_records.tres"
const LOOT := "res://shared/catalogs/equipment/loot_records.tres"
const PLAYER := "res://shared/catalogs/campaign/player_progression_records.tres"
const ENEMIES := "res://shared/catalogs/combat/enemy_scaling.tres"
const COMBAT_LIFETIMES := "res://shared/catalogs/campaign/combat_lifetime_rules.tres"
const COMBAT_FEEDBACK := "res://shared/catalogs/combat/combat_feedback.tres"
const IMPACT_FEEDBACK := "res://shared/catalogs/combat/impact_feedback.tres"
const STAMINA := "res://shared/catalogs/combat/stamina_rules.tres"
const TELEGRAPH_TIMING := "res://shared/combat/telegraphs/telegraph_rules.tres"
const ATTACK_TEMPO := "res://shared/catalogs/combat/attack_tempo.tres"
const WEAPON_DAMAGE := "res://shared/catalogs/equipment/player_weapon_balance.tres"
const MELEE_CONTACT := "res://shared/catalogs/combat/melee_contact.tres"
const WEAPON_HIT_SHAKE := "res://shared/equipment/weapon_hit_shake.tres"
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

const GROUPS := [
	{"id": "enemies", "name": "Enemies", "categories": [
		{"name": "Enemy scenes and stats", "label": "Enemies", "aliases": ["Enemy scenes"],
			"description": "Enemy health, defenses, movement, and ability references by archetype.",
			"directory": ENEMY_SCENES, "scenes": true, "nested": true},
		{"name": "Enemy scaling", "label": "Enemy scaling",
			"description": "Enemy Life, damage, speed, attack timing, and projectile scaling by level.",
			"path": ENEMIES},
		{"name": "Enemy rarity edge color", "label": "Enemy rarity outlines",
			"description": "Outline colors and presentation for enemy rarity.",
			"path": ENEMY_RARITY_STYLE},
	]},
	{"id": "abilities", "name": "Abilities", "categories": [
		{"name": "Abilities", "label": "Abilities",
			"description": "Player and enemy moves, including attack footprints, timing, and damage.",
			"directory": ABILITIES, "class_name": "AbilityDefinition"},
		{"name": "Projectiles", "label": "Projectiles", "route_id": "ability.projectiles",
			"description": "Reusable projectile scenes, flight visuals, tint, and presentation.",
			"directory": ABILITIES, "class_name": "AbilityProjectile"},
		{"name": "Deliveries", "label": "Deliveries", "route_id": "ability.deliveries",
			"description": "Shared delivery definitions with their editable geometry, timing, and linked assets.",
			"directory": ABILITIES, "class_name": "AbilityDelivery"},
		{"name": "Presentation presets", "label": "Presentation presets", "route_id": "ability.presentation",
			"description": "Shared phase sound and visual choices linked by abilities.",
			"directory": ABILITIES, "class_name": "AbilityPresentation"},
		{"name": "Attack timing", "label": "Attack tempo",
			"description": "The cap and modifiers that convert authored attack timings into gameplay time.",
			"path": ATTACK_TEMPO},
		{"name": "Floor warning timing", "label": "Floor warnings",
			"description": "Player escape time and timing limits for ground warnings.",
			"path": TELEGRAPH_TIMING},
	]},
	{"id": "effects", "name": "Effects", "categories": [
		{"name": "Effects", "label": "Effects", "aliases": ["Status effects"],
			"description": "Rules for status effects applied by combat and abilities.",
			"directory": EFFECTS, "class_name": "EffectDefinition"},
		{"name": "Combat lifetimes", "label": "Combat lifetimes",
			"description": "Persistence of fallen enemies and the Training Ground's weapon trace overlay.",
			"path": COMBAT_LIFETIMES},
		{"name": "Directional hit reactions", "label": "Enemy hit reactions",
			"description": "Enemy flinch directions and reactions to weapon and spell hits.",
			"path": COMBAT_FEEDBACK},
		{"name": "Overkill and severance", "label": "Overkill & severance",
			"description": "Body resistance, severance, corpse impulse, and live knockback.",
			"path": IMPACT_FEEDBACK},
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
		{"name": "Affix tiers", "label": "Affix tiers",
			"description": "Minimum item levels and stat roll multipliers for each tier.",
			"path": AFFIXES, "field": &"tier_levels", "tier": true},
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
		{"name": "Item power", "label": "Item power by level",
			"description": "Attack and defense scaling points by item level.",
			"path": GEAR, "fields": [&"power_by_level"]},
	]},
	{"id": "weapons", "name": "Weapons", "categories": [
		{"name": "Weapon scenes and animations", "label": "Weapons",
			"description": "Weapon scenes, attack clips, combo timing, and per-weapon impact shake.",
			"directory": WEAPON_SCENES, "scenes": true, "nested": true},
		{"name": "Weapon damage", "label": "Weapon damage",
			"description": "Damage shares for charged two-handers, cleaves, and forked staff bolts.",
			"path": WEAPON_DAMAGE},
		{"name": "Melee contact profiles", "label": "Melee contact",
			"description": "Weapon sweep reach and cleave budgets for light and charged attacks.",
			"path": MELEE_CONTACT, "field": &"families"},
		{"name": "Shared melee contact rules", "label": "Melee rules",
			"description": "Contact angles, downcut targeting, refuge sweep size, and cleave power and mass.",
			"path": MELEE_CONTACT},
		{"name": "First-person weapon motion", "label": "First-person motion",
			"nav_label": "First-person rig",
			"description": "Shared first-person sway, step motion, and movement response.",
			"path": WEAPON_MOTION},
		{"name": "Weapon bob styles", "label": "Motion styles",
			"description": "Reusable weapon movement profiles assigned to weapon scenes.",
			"directory": WEAPON_BOB_STYLES, "class_name": "WeaponBobStyle"},
		{"name": "Legendary weapon effects", "label": "Legendary strikes",
			"description": "Legendary perks triggered by melee hits, attack chains, and tempo.",
			"path": WEAPON_LEGENDARIES},
		{"name": "Legendary caster effects", "label": "Legendary casting",
			"description": "Legendary perks tied to staff hits and abilities.",
			"path": CASTER_LEGENDARIES},
	]},
	{"id": "player", "name": "Player", "categories": [
		{"name": "Player movement and charge", "label": "Movement & charge",
			"nav_label": "Move & charge",
			"description": "Player movement speeds and the shared attack input and charge settings.",
			"path": PLAYER_SCENE, "scene": true},
		{"name": "Stamina and guard", "label": "Stamina & guard",
			"description": "Stamina, blocking costs, guard breaks, and recovery.",
			"path": STAMINA},
		{"name": "Player progression", "label": "Player progression",
			"description": "Experience requirements, attribute bonuses, and combat level-gap penalties.",
			"path": PLAYER},
		{"name": "Player Life by level", "label": "Life by level",
			"description": "Base maximum Life at each authored character level.",
			"path": PLAYER, "fields": [&"life_by_level"]},
		{"name": "Defensive legendary effects", "label": "Legendary defense",
			"nav_label": "Legendary guard",
			"description": "Legendary perks triggered by blocks, stuns, and incoming damage.",
			"path": DEFENSIVE_LEGENDARIES},
	]},
	{"id": "cards", "name": "Cards", "categories": [
		{"name": "Card definitions", "label": "Card definitions",
			"description": "Card effects, quantities, durations, and sound.",
			"path": LOOT, "field": &"cards"},
		{"name": "Card drop chances", "label": "Card drop odds",
			"description": "Chance for each enemy rarity to yield an eligible card in the card reward table.",
			"path": LOOT, "field": &"card_chances"},
		{"name": "Card rarity weights", "label": "Card rarity weights",
			"description": "Relative card rarity weights for eligible drops.",
			"path": LOOT, "field": &"card_weights"},
		{"name": "Legendary card eligibility",
			"description": "The independent eligibility roll for legendary cards.",
			"path": LOOT, "fields": [&"legendary_card_eligibility"]},
	]},
	{"id": "loot", "name": "Loot & merchants", "categories": [
		{"name": "Item rarity tables", "label": "Gear rarity",
			"description": "Rarity floors and upgrade odds by reward source.",
			"path": LOOT, "field": &"item_profiles"},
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
	var family := scene_path.get_file().get_basename()
	if scene_path == _scene_path(WEAPON_SCENES, family) and HitShake.has_weapon(family):
		return WEAPON_HIT_SHAKE
	return ""


static func describe_records(category: Dictionary, resource: Resource) -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	if category.get("scene", false):
		return [{"name": category.name, "id": "", "path": category.path, "scene": true}]
	if category.has("directory"):
		if category.get("scenes", false):
			for folder: String in DirAccess.get_directories_at(category.directory):
				var path := _scene_path(category.directory, folder)
				if ResourceLoader.exists(path, "PackedScene"):
					var identity := _enemy_identity(path, folder) if category.directory == ENEMY_SCENES else {}
					var row := {"name": identity.get("name", folder.capitalize()), "id": folder,
						"path": path, "scene": true}
					if identity.has("archetype_id"):
						row["archetype_id"] = identity.archetype_id
					rows.append(row)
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
	return _tres_paths(_owned_resource_roots(ABILITIES, "abilities"))


static func ability_users(path: String) -> PackedStringArray:
	var names := PackedStringArray()
	var references: Dictionary[String, bool] = {}
	for ability_path: String in ability_paths():
		if not _depends_on(ability_path, path, references):
			continue
		var ability := ResourceLoader.load(ability_path) as AbilityDefinition
		if ability != null:
			names.append(ability.display_name if not ability.display_name.is_empty()
				else ability_path.get_file().get_basename().capitalize())
	names.sort()
	return names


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
	return _tres_paths(_owned_resource_roots(EFFECTS, "effects"))


static func _scene_path(root: String, slug: String) -> String:
	return root.path_join(slug).path_join(slug + ".tscn")


static func _owned_resource_roots(shared_root: String, category: String) -> Array[String]:
	var roots: Array[String] = [shared_root, PLAYER_SCENE.get_base_dir().path_join(category)]
	for owner_root: String in [ENEMY_SCENES, WEAPON_SCENES]:
		for owner: String in DirAccess.get_directories_at(owner_root):
			roots.append(owner_root.path_join(owner).path_join(category))
	return roots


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
		if filename.get_extension() == "tres":
			paths.append(directory.path_join(filename))
	for folder: String in DirAccess.get_directories_at(directory):
		_collect_tres(directory.path_join(folder), paths)


static func _has_script_class(entry: Resource, wanted: String) -> bool:
	var script := entry.get_script() as Script
	while script != null:
		if script.get_global_name() == wanted:
			return true
		script = script.get_base_script()
	return false

