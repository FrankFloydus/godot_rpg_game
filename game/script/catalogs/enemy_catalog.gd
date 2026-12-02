extends RefCounted

## Returned when no active enemy qualifies for the spawn pool.
const NO_ARCHETYPE_ID := -1
## IDs below this value were reserved by the retired roster and its earlier revisions.
const FIRST_NEW_ARCHETYPE_ID := 57
const BONEWORN_MAGUS_ID := 57

# Keys are persistent archetype IDs used by the Bestiary and character history.
const _SCENES: Dictionary[int, PackedScene] = {
	BONEWORN_MAGUS_ID: preload("res://scenes/enemies/boneworn/magus/boneworn_magus_enemy.tscn"),
}

static var ARCHETYPES: Dictionary[int, Dictionary] = _read_archetypes()


static func is_retired(archetype_id: int) -> bool:
	return archetype_id >= 0 and archetype_id < FIRST_NEW_ARCHETYPE_ID


static func instantiate(archetype_id: int) -> CharacterBody3D:
	if not ARCHETYPES.has(archetype_id):
		return null
	var scene := _SCENES.get(archetype_id) as PackedScene
	return scene.instantiate() as CharacterBody3D if scene != null else null


static func scene_path(archetype_id: int) -> String:
	if not ARCHETYPES.has(archetype_id):
		return ""
	var scene := _SCENES.get(archetype_id) as PackedScene
	return scene.resource_path if scene != null else ""

static func action_ids(archetype_id: int) -> Array:
	return ARCHETYPES.get(archetype_id, {}).get("actions", [])


static func behavior_for(archetype_id: int) -> Dictionary:
	return ARCHETYPES.get(archetype_id, {}).get("behavior", {})


static func pick_archetype(level: int, rng: RandomNumberGenerator, roster_count: int = -1) -> int:
	var weighted: Array[int] = []
	for id in ARCHETYPES:
		if roster_count >= 0 and id >= roster_count:
			break
		if not bool(ARCHETYPES[id].get("spawn_in_pool", true)):
			continue
		var first_level: int = ARCHETYPES[id]["level"]
		if first_level <= level:
			weighted.append(id)
			if first_level >= level - 2:
				weighted.append(id)
	if weighted.is_empty():
		return NO_ARCHETYPE_ID
	return weighted[rng.randi_range(0, weighted.size() - 1)]


static func _read_archetypes() -> Dictionary[int, Dictionary]:
	var definitions: Dictionary[int, Dictionary] = {}
	for id in _SCENES:
		if id < FIRST_NEW_ARCHETYPE_ID:
			push_error("Enemy archetype ID %d cannot be registered. Use %d or higher." % [id, FIRST_NEW_ARCHETYPE_ID])
			continue
		var scene := _SCENES[id]
		var actor := scene.instantiate()
		var definition: Dictionary = actor.definition().duplicate()
		assert(definition.get("id") == id, "Archetype ID mismatch in %s, expected %d." % [scene.resource_path, id])
		definition["hp"] = actor.base_life
		definition["damage"] = actor.base_attack_damage
		definition["speed"] = actor.base_move_speed
		definition["abilities"] = actor.ability_loadout.duplicate()
		definition["traits"] = actor.combat_traits()
		var actions: Array[String] = []
		for ability in actor.ability_loadout:
			if ability == null:
				continue
			if ability.action_key == "cobweb":
				definition["cobweb"] = true
			elif ability.runtime_profile().has("shape"):
				actions.append(ability.action_key)
		definition["actions"] = actions
		actor.free()
		definitions[id] = definition
	return definitions
