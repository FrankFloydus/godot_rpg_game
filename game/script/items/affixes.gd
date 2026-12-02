extends RefCounted

const RECORDS := preload("res://shared/catalogs/equipment/affix_records.tres")

static var LEVELS: Array[int]:
	get:
		return RECORDS.tier_levels
static var TIER_MULTIPLIERS: Array[float]:
	get:
		return RECORDS.tier_multipliers


# A single explicit affix can grant multiple related stats and occupies one slot.
static var PREFIXES: Array[Dictionary]:
	get:
		return RECORDS.prefixes

static var SUFFIXES: Array[Dictionary]:
	get:
		return RECORDS.suffixes

static var MATERIALS: Dictionary = ordered_materials()

static var RECIPES: Array[Dictionary]:
	get:
		return RECORDS.recipes


static func ordered_materials(records: Resource = RECORDS) -> Dictionary:
	# ResourceSaver sorts dictionary keys. Keep the original order for seeded drops.
	var ordered := {}
	for id: String in records.material_order:
		if records.materials.has(id):
			ordered[id] = records.materials[id]
	ordered.merge(records.materials)
	return ordered
