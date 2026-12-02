extends RefCounted

# Keys are persistent archetype IDs used by the bestiary and character history.
const _SCENES: Dictionary[int, PackedScene] = {
	0: preload("res://scenes/enemies/grave_thrall/grave_thrall.tscn"),
	1: preload("res://scenes/enemies/ossuary_archer/ossuary_archer.tscn"),
	2: preload("res://scenes/enemies/ashen_hound/ashen_hound.tscn"),
	3: preload("res://scenes/enemies/barrow_crawler/barrow_crawler.tscn"),
	4: preload("res://scenes/enemies/rotmouth/rotmouth.tscn"),
	5: preload("res://scenes/enemies/cinder_acolyte/cinder_acolyte.tscn"),
	6: preload("res://scenes/enemies/crypt_guard/crypt_guard.tscn"),
	7: preload("res://scenes/enemies/pale_widow/pale_widow.tscn"),
	8: preload("res://scenes/enemies/gutter_marksman/gutter_marksman.tscn"),
	9: preload("res://scenes/enemies/grave_moth/grave_moth.tscn"),
	10: preload("res://scenes/enemies/mire_husk/mire_husk.tscn"),
	11: preload("res://scenes/enemies/wailing_remnant/wailing_remnant.tscn"),
	12: preload("res://scenes/enemies/carrion_brute/carrion_brute.tscn"),
	13: preload("res://scenes/enemies/ironbound_reaper/ironbound_reaper.tscn"),
	14: preload("res://scenes/enemies/soot_revenant/soot_revenant.tscn"),
	15: preload("res://scenes/enemies/thornback/thornback.tscn"),
	16: preload("res://scenes/enemies/sepulcher_colossus/sepulcher_colossus.tscn"),
	17: preload("res://scenes/enemies/hollow_cantor/hollow_cantor.tscn"),
	18: preload("res://scenes/enemies/chalice_fiend/chalice_fiend.tscn"),
	19: preload("res://scenes/enemies/dread_knight/dread_knight.tscn"),
	20: preload("res://scenes/enemies/mire_censer/mire_censer.tscn"),
	21: preload("res://scenes/enemies/bell_warden/bell_warden.tscn"),
	22: preload("res://scenes/enemies/wax_brood/wax_brood.tscn"),
	23: preload("res://scenes/enemies/hollow_standard/hollow_standard.tscn"),
	24: preload("res://scenes/enemies/grave_burrower/grave_burrower.tscn"),
	25: preload("res://scenes/enemies/grave_legate/grave_legate.tscn"),
	26: preload("res://scenes/enemies/grave_reclaimer/grave_reclaimer.tscn"),
	27: preload("res://scenes/enemies/crypt_scurrer/crypt_scurrer.tscn"),
	28: preload("res://scenes/enemies/manymouth_choir/manymouth_choir.tscn"),
	29: preload("res://scenes/enemies/saltjaw_croaker/saltjaw_croaker.tscn"),
	30: preload("res://scenes/enemies/shroudback/shroudback.tscn"),
	31: preload("res://scenes/enemies/rattlewing/rattlewing.tscn"),
	32: preload("res://scenes/enemies/saltblind_lamprey/saltblind_lamprey.tscn"),
	33: preload("res://scenes/enemies/marrow_stilt/marrow_stilt.tscn"),
	34: preload("res://scenes/enemies/tallow_gastropod/tallow_gastropod.tscn"),
	36: preload("res://scenes/enemies/suture_spindle/suture_spindle.tscn"),
	37: preload("res://scenes/enemies/lantern_polyp/lantern_polyp.tscn"),
	40: preload("res://scenes/enemies/reliquary_tick/reliquary_tick.tscn"),
	41: preload("res://scenes/enemies/cinder_urchin/cinder_urchin.tscn"),
	42: preload("res://scenes/enemies/marrow_kite/marrow_kite.tscn"),
	43: preload("res://scenes/enemies/pallid_bell/pallid_bell.tscn"),
	44: preload("res://scenes/enemies/slag_millipede/slag_millipede.tscn"),
	55: preload("res://scenes/enemies/ossuary_magus/ossuary_magus.tscn"),
	56: preload("res://scenes/enemies/ossuary_magus_tripo/ossuary_magus_tripo.tscn"),
}

static var ARCHETYPES: Dictionary[int, Dictionary] = _read_archetypes()


static func instantiate(archetype_id: int) -> CharacterBody3D:
	var scene := _SCENES.get(archetype_id) as PackedScene
	return scene.instantiate() as CharacterBody3D if scene != null else null


static func scene_path(archetype_id: int) -> String:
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
	return weighted[rng.randi_range(0, weighted.size() - 1)]


static func _read_archetypes() -> Dictionary[int, Dictionary]:
	var definitions: Dictionary[int, Dictionary] = {}
	for id in _SCENES:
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
