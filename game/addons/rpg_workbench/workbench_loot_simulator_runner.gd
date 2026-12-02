@tool
extends RefCounted

const Items := preload("res://script/items/items.gd")
const CardCatalog := preload("res://script/catalogs/card_catalog.gd")
const AffixData := preload("res://script/items/affixes.gd")
const BaseData := preload("res://script/items/bases.gd")
const SAMPLE_LIMIT := 100

enum Source { GEAR, CARDS, MERCHANT, MATERIALS }

var source: Source
var requested: int
var completed := 0
var outcome_count := 0
var drop_count := 0
var rarity_counts: Dictionary = {}
var drop_rows: Dictionary = {}
var samples: Array[Dictionary] = []

var _level: int
var _profile: String
var _loot_rarity: float
var _base: Dictionary
var _offers: int
var _collect: bool
var _unavailable: Dictionary = {}
var _cards: Dictionary = {}
var _materials: Dictionary = {}
var _loot: Resource
var _rng := RandomNumberGenerator.new()


func _init(options: Dictionary, loot: Resource, affixes: Resource) -> void:
	source = options.source
	requested = options.rolls
	_level = options.level
	_profile = options.get("profile", "normal")
	_loot_rarity = options.get("loot_rarity", 0.0)
	_base = options.get("base", {}).duplicate(true)
	_offers = options.get("offers", 7)
	_collect = options.get("collect", false)
	_loot = loot
	_rng.seed = options.seed
	if source == Source.CARDS:
		_cards = CardCatalog.ordered_cards(loot)
		if options.get("exclude_starters", true):
			for id in CardCatalog.STARTERS:
				_unavailable[id] = true
	if source == Source.MATERIALS:
		_materials = AffixData.ordered_materials(affixes)


func advance(batch_size: int) -> void:
	for index in mini(batch_size, requested - completed):
		completed += 1
		match source:
			Source.GEAR:
				_record_gear(Items.roll_item(_level, _profile, _rng, _loot_rarity, _base, _loot))
			Source.CARDS:
				_roll_card()
			Source.MERCHANT:
				var stock := Items.roll_vendor(_level, _rng, _offers, _loot)
				for offer in stock.size():
					_record_gear(stock[offer], offer + 1)
			Source.MATERIALS:
				var id := Items.material_drop(_level, _rng, _materials)
				if id.is_empty():
					_record_empty()
				else:
					_record(id, _materials[id].get("name", id), "Material")


func _roll_card() -> void:
	var id := CardCatalog.roll_drop(_level, _profile, _unavailable, _rng, _loot, _cards)
	if id.is_empty():
		_record_empty()
		return
	if _collect:
		_unavailable[id] = true
	var card: Dictionary = _cards[id]
	_record(id, card.get("name", id), String(card.get("rarity", "normal")).capitalize())


func _record_gear(item: Dictionary, offer: int = 0) -> void:
	if item.is_empty():
		_record_empty(offer)
		return
	var base_name: String = item.get("base_name", "Gear")
	var name: String = item.get("name", base_name)
	var rarity := String(item.get("rarity", "normal")).capitalize()
	var id: String = item.get("legendary_id", item.get("base_id", base_name))
	var group_name := name if rarity == "Legendary" else base_name
	var type: Dictionary = BaseData.TYPES.get(item.get("type", ""), {})
	var detail := "%s  ·  Item level %d" % [type.get("name", base_name), item.get("item_level", _level)]
	if offer > 0:
		detail += "  ·  %d gold" % item.get("price", 0)
	_record(id, group_name, rarity, name, detail, offer)


func _record_empty(offer: int = 0) -> void:
	_record("", "No drop", "No drop", "", "", offer)


func _record(id: String, name: String, rarity: String, sample_name: String = "",
		detail: String = "", offer: int = 0) -> void:
	outcome_count += 1
	rarity_counts[rarity] = int(rarity_counts.get(rarity, 0)) + 1
	if not id.is_empty():
		drop_count += 1
		var group_key := "%s/%s" % [id, rarity]
		var row: Dictionary = drop_rows.get(group_key, {"name": name, "rarity": rarity, "count": 0})
		row.count += 1
		drop_rows[group_key] = row
	if samples.size() < SAMPLE_LIMIT:
		samples.append({
			"roll": completed, "offer": offer, "name": name if sample_name.is_empty() else sample_name,
			"rarity": rarity, "detail": detail,
		})
