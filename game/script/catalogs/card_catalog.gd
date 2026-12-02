extends RefCounted
## Player combat cards. Art coordinates index the two manuscript atlases.

const LOOT := preload("res://shared/catalogs/equipment/loot_records.tres")
const DEFINITIONS := "res://scenes/items/cards/definitions/"

const STARTERS: Array[String] = ["red_mercy", "cinder_circle", "iron_oath"]
const SLOTS := 3
const COLORS := {
	"normal": Color("#d4c1a1"), "magic": Color("#a3b9de"),
	"rare": Color("#e7bd6a"), "legendary": Color("#e78651"),
}
const HOVER_SOUND := &"card_hover"
const ELEMENT_SOUNDS := {
	"fire": &"card_use_fire", "cold": &"card_use_cold",
	"lightning": &"card_use_lightning", "physical": &"card_use_physical",
}
static var RECORDS: Dictionary[String, CardDefinition] = _ordered_records(LOOT)
static var CARDS: Dictionary = _presentation_rows(RECORDS)
static var DROP_CHANCES: Dictionary:
	get:
		return LOOT.card_chances
static var DROP_WEIGHTS: Dictionary:
	get:
		return LOOT.card_weights


static func color(card: Dictionary) -> Color:
	return COLORS.get(card.get("rarity", "normal"), COLORS.normal)


static func record(id: String) -> CardDefinition:
	return RECORDS.get(id)


static func default_use_sound(card: CardDefinition) -> StringName:
	var healing := false
	var guard := false
	for application in card.effect_applications:
		if application == null or application.effect == null:
			continue
		match application.effect.archetype:
			EffectDefinition.Archetype.SUMMON_ACTORS:
				return &"card_use_summon"
			EffectDefinition.Archetype.DAMAGE:
				return ELEMENT_SOUNDS.get(application.effect.damage_type, &"spell_cast")
			EffectDefinition.Archetype.STATUS:
				if not application.effect.damage_type.is_empty() and application.area > 0.0:
					return ELEMENT_SOUNDS.get(application.effect.damage_type, &"spell_cast")
			EffectDefinition.Archetype.RESTORE_LIFE:
				healing = application.resolved_magnitude() > 0.0
			EffectDefinition.Archetype.DAMAGE_REDUCTION, EffectDefinition.Archetype.RESTORE_STAMINA:
				guard = true
	if healing:
		return &"card_use_heal"
	if guard:
		return &"card_use_guard"
	return &"card_use_buff"


static func roll_drop(depth: int, monster_rarity: String, unavailable: Dictionary,
		rng: RandomNumberGenerator, loot: Resource = LOOT, catalog: Variant = null) -> String:
	var chance := float(loot.card_chances.get(monster_rarity, 0.0))
	if chance <= 0.0 or rng.randf() >= chance:
		return ""
	var weights: Dictionary = loot.card_weights.get(monster_rarity, {})
	var cards: Dictionary = CARDS if catalog == null else catalog
	var eligible: Array[String] = []
	var cutoffs := PackedFloat32Array()
	var total := 0.0
	for id: String in cards:
		var card: Dictionary = cards[id]
		var weight := float(weights.get(card.rarity, 0.0))
		if bool(card.get("training_only", false)) or unavailable.has(id) \
				or depth < int(card.get("minimum_depth", 1)) or weight <= 0.0:
			continue
		# Keep the legendary chance bounded even when the common collection is complete.
		if card.rarity == "legendary" and rng.randf() >= loot.legendary_card_eligibility:
			continue
		total += weight
		eligible.append(id)
		cutoffs.append(total)
	if eligible.is_empty():
		return ""
	var roll := rng.randf() * total
	for index in eligible.size():
		if roll < cutoffs[index]:
			return eligible[index]
	return eligible.back()


static func ordered_cards(loot: Resource = LOOT) -> Dictionary:
	return _presentation_rows(_ordered_records(loot))


static func _ordered_records(loot: Resource) -> Dictionary[String, CardDefinition]:
	var ordered: Dictionary[String, CardDefinition] = {}
	for card: CardDefinition in loot.card_definitions:
		if card != null and not card.id.is_empty() and not ordered.has(String(card.id)):
			ordered[String(card.id)] = card
	# Built-in order is explicit. Newly authored records append by ID to keep seeded rolls stable.
	var discovered: Dictionary[String, CardDefinition] = {}
	var files := ResourceLoader.list_directory(DEFINITIONS)
	files.sort()
	for file in files:
		if file.get_extension() != "tres":
			continue
		var card := load(DEFINITIONS + file) as CardDefinition
		if card == null or not card.validation_error().is_empty():
			continue
		var id := String(card.id)
		if not ordered.has(id) and not discovered.has(id):
			discovered[id] = card
	var ids := discovered.keys()
	ids.sort()
	for id in ids:
		ordered[id] = discovered[id]
	return ordered


static func _presentation_rows(records: Dictionary[String, CardDefinition]) -> Dictionary:
	var cards := {}
	for id in records:
		var card := records[id]
		cards[id] = {"name": card.display_name, "description": card.description,
			"art": card.art_index, "rarity": card.rarity, "minimum_depth": card.minimum_depth,
			"training_only": card.training_only}
	return cards
