extends SceneTree

const Layout := preload("res://addons/rpg_workbench/workbench_loot_simulator.tscn")
const Runner := preload("res://addons/rpg_workbench/workbench_loot_simulator_runner.gd")
const Items := preload("res://script/items/items.gd")
const Cards := preload("res://script/catalogs/card_catalog.gd")
const Affixes := preload("res://script/items/affixes.gd")

const SEED := 843127
const TRIALS := 256

var _failures := 0


func _initialize() -> void:
	_check_simulation.call_deferred()


func _check_simulation() -> void:
	var loot := ResourceLoader.load(Items.LOOT.resource_path, "Resource", ResourceLoader.CACHE_MODE_IGNORE)
	var affix_records := ResourceLoader.load(Affixes.RECORDS.resource_path, "Resource", ResourceLoader.CACHE_MODE_IGNORE)
	_check(loot != Items.LOOT and affix_records != Affixes.RECORDS, "Simulation resources are separate instances")
	var rng := RandomNumberGenerator.new()
	var expected_counts: Dictionary = {}
	var settings := {"source": Runner.Source.GEAR, "level": 30, "profile": "rare", "loot_rarity": 90.0,
		"rolls": TRIALS, "seed": SEED}
	var gear := Runner.new(settings, loot, affix_records)
	gear.advance(TRIALS)
	rng.seed = SEED
	for index in TRIALS:
		var item := Items.roll_item(30, "rare", rng, 90.0)
		_increment(expected_counts, String(item.rarity).capitalize())
		if index < Runner.SAMPLE_LIMIT:
			_check(gear.samples[index].name == item.name, "Gear sample %d matches the runtime roll" % index)
	_check(gear.rarity_counts == expected_counts and gear.drop_count == TRIALS, "Gear totals match all runtime rolls")
	_check(gear.samples.size() == Runner.SAMPLE_LIMIT, "Samples are bounded while counts include every roll")
	var replay := Runner.new(settings, loot, affix_records)
	replay.advance(17)
	replay.advance(TRIALS)
	_check(replay.drop_rows == gear.drop_rows and replay.samples == gear.samples,
		"Batch size does not affect seed replay")

	settings.source = Runner.Source.MERCHANT
	settings.offers = 7
	var merchant := Runner.new(settings, loot, affix_records)
	merchant.advance(TRIALS)
	_check(merchant.completed == TRIALS and merchant.outcome_count == TRIALS * 7,
		"Merchant rates use individual offers while roll counts use restocks")
	rng.seed = SEED
	var stock := Items.roll_vendor(30, rng, 7)
	for index in stock.size():
		_check(merchant.samples[index].name == stock[index].name and merchant.samples[index].offer == index + 1,
			"Merchant sample %d matches actual stock and position" % index)

	settings.source = Runner.Source.CARDS
	var card_run := Runner.new(settings, loot, affix_records)
	card_run.advance(TRIALS)
	var unavailable: Dictionary = {}
	for id in Cards.STARTERS:
		unavailable[id] = true
	rng.seed = SEED
	expected_counts.clear()
	for index in TRIALS:
		var card_id := Cards.roll_drop(30, "rare", unavailable, rng)
		var expected_rarity := "No drop" if card_id.is_empty() else String(Cards.CARDS[card_id].rarity).capitalize()
		_increment(expected_counts, expected_rarity)
		if index < Runner.SAMPLE_LIMIT:
			var expected_name: String = "No drop" if card_id.is_empty() else Cards.CARDS[card_id].name
			_check(card_run.samples[index].name == expected_name, "Card roll %d matches the runtime roll" % index)
	_check(card_run.rarity_counts == expected_counts and card_run.outcome_count == TRIALS,
		"Card counts use attempts including no-drop outcomes")
	var original_chances: Dictionary = Cards.DROP_CHANCES.duplicate()
	loot.card_chances = {"rare": 0.0}
	var no_cards := Runner.new(settings, loot, affix_records)
	no_cards.advance(TRIALS)
	_check(no_cards.drop_count == 0 and no_cards.rarity_counts["No drop"] == TRIALS,
		"Simulation honors a supplied card table")
	_check(Cards.DROP_CHANCES == original_chances, "The supplied table leaves the runtime catalog intact")
	loot.card_chances = {"rare": 1.0}
	settings.collect = true
	var collection := Runner.new(settings, loot, affix_records)
	collection.advance(TRIALS)
	_check(collection.drop_count > 0 and collection.drop_count == collection.drop_rows.size(),
		"Collection mode grants each eligible card at most once")

	settings.source = Runner.Source.MATERIALS
	var materials := Runner.new(settings, loot, affix_records)
	materials.advance(TRIALS)
	rng.seed = SEED
	for index in Runner.SAMPLE_LIMIT:
		var material_id := Items.material_drop(30, rng)
		_check(materials.samples[index].name == Items.material_name(material_id),
			"Material sample %d matches the runtime roll" % index)
	_check(materials.drop_count == TRIALS, "Counts include the complete material run")

	var widget := Layout.instantiate()
	root.add_child(widget)
	widget.get_node("%Rolls").value = TRIALS
	widget.get_node("%Seed").text = str(SEED)
	widget.get_node("%Run").pressed.emit()
	_check(widget.get_node("%Results").visible and widget.get_node("%Summary").text.contains("256 rolls"),
		"Run simulation renders result counts through the packed scene: %s (%s)" % [
			widget.get_node("%Summary").text, widget.get_node("%Status").text,
		])
	var source: OptionButton = widget.get_node("%Source")
	source.select(2)
	source.item_selected.emit(2)
	widget.get_node("%Run").pressed.emit()
	while widget._running:
		await process_frame
	_check(widget.get_node("%Summary").text.contains("1792 offers"),
		"Merchant UI shows the offer denominator: %s" % widget.get_node("%Summary").text)
	widget.get_node("%ResultView").current_tab = 2
	_check(widget.get_node("%Table").get_root().get_child_count() == Runner.SAMPLE_LIMIT,
		"Samples tab shows its capped individual outcomes")
	widget.get_node("%Rolls").value = 10000
	widget.get_node("%Run").pressed.emit()
	widget.get_node("%Cancel").pressed.emit()
	while widget._running:
		await process_frame
	_check(widget.get_node("%Status").text.begins_with("Stopped.") and widget._run.completed < 10000,
		"Stop keeps only the completed merchant rolls")
	widget.queue_free()
	print("Workbench loot simulator: %d failures across four modes and UI replay." % _failures)
	quit(_failures > 0)


func _increment(counts: Dictionary, key: String) -> void:
	counts[key] = int(counts.get(key, 0)) + 1


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		push_error(message)
