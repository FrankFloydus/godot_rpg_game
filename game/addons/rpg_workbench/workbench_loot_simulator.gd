@tool
extends ScrollContainer

const Runner := preload("res://addons/rpg_workbench/workbench_loot_simulator_runner.gd")
const BaseData := preload("res://script/items/bases.gd")
const LOOT_PATH := "res://shared/catalogs/equipment/loot_records.tres"
const AFFIX_PATH := "res://shared/catalogs/equipment/affix_records.tres"
const RARITIES := ["Normal", "Magic", "Rare", "Legendary"]

@onready var _source: OptionButton = %Source
@onready var _rolls: SpinBox = %Rolls
@onready var _level: SpinBox = %Level
@onready var _profile: OptionButton = %Profile
@onready var _loot_rarity: SpinBox = %LootRarity
@onready var _base: OptionButton = %Base
@onready var _offers: SpinBox = %Offers
@onready var _seed: LineEdit = %Seed
@onready var _table: Tree = %Table

var _loot: Resource
var _run: Runner
var _running := false
var _stop_requested := false


func _ready() -> void:
	_source.add_item("Gear drops", Runner.Source.GEAR)
	_source.add_item("Card drops", Runner.Source.CARDS)
	_source.add_item("Merchant stock", Runner.Source.MERCHANT)
	_source.add_item("Crafting materials", Runner.Source.MATERIALS)
	_source.item_selected.connect(_change_source)
	_level.value_changed.connect(_change_level)
	for control: SpinBox in [_rolls, _loot_rarity, _offers]:
		control.value_changed.connect(_mark_stale.unbind(1))
	for control: OptionButton in [_profile, _base]:
		control.item_selected.connect(_mark_stale.unbind(1))
	%ExcludeStarters.toggled.connect(_mark_stale.unbind(1))
	%Collect.toggled.connect(_mark_stale.unbind(1))
	_seed.text_changed.connect(_mark_stale.unbind(1))
	_seed.text_submitted.connect(_start.unbind(1))
	%NewSeed.pressed.connect(_new_seed)
	%Run.pressed.connect(_start)
	%Cancel.pressed.connect(func() -> void: _stop_requested = true)
	%EditInputs.pressed.connect(_edit_inputs)
	%ResultView.tab_changed.connect(_render_results.unbind(1))
	_table.set_column_expand(1, false)
	_table.set_column_expand(2, false)
	_table.set_column_title_alignment(0, HORIZONTAL_ALIGNMENT_LEFT)
	_table.set_column_title_alignment(1, HORIZONTAL_ALIGNMENT_RIGHT)
	_table.set_column_title_alignment(2, HORIZONTAL_ALIGNMENT_RIGHT)
	_table.set_column_clip_content(0, true)
	_table.set_column_clip_content(1, true)
	_table.set_column_clip_content(2, true)
	_loot = ResourceLoader.load(LOOT_PATH, "Resource", ResourceLoader.CACHE_MODE_IGNORE)
	_change_source(0)


func _change_source(_index: int) -> void:
	var mode := _source.get_selected_id()
	var gear := mode == Runner.Source.GEAR
	var cards := mode == Runner.Source.CARDS
	%ProfileInput.visible = gear or cards
	%RarityInput.visible = gear
	%BaseInput.visible = gear
	%OffersInput.visible = mode == Runner.Source.MERCHANT
	%CardOptions.visible = cards
	var level_help := "Level used by the game to decide which gear can roll and scale its stats."
	%LevelLabel.text = "Item level"
	match mode:
		Runner.Source.CARDS:
			%LevelLabel.text = "Depth"
			level_help = "Expedition depth used to check each card's minimum drop depth."
		Runner.Source.MERCHANT:
			%LevelLabel.text = "Depth"
			level_help = "Wares use this depth for their item levels, base selection, and markup, up to the saved merchant cap."
		Runner.Source.MATERIALS:
			%LevelLabel.text = "Drop level"
			level_help = "The material pool contains all records with a minimum level at or below this level."
	%LevelLabel.tooltip_text = level_help
	_level.tooltip_text = level_help
	%ProfileLabel.text = "Enemy rarity" if cards else "Drop profile"
	var profile_help := "Enemy rarity used to select the card drop chance and card rarity weights." if cards else "Saved source profile for minimum rarity and higher-rarity probabilities."
	%ProfileLabel.tooltip_text = profile_help
	_profile.tooltip_text = profile_help
	_refresh_profiles("rare" if cards else "normal")
	_refresh_bases()
	_mark_stale()


func _refresh_profiles(preferred: String) -> void:
	var keys: Array = ["normal"]
	if _loot != null:
		if _source.get_selected_id() == Runner.Source.CARDS:
			for rarity: String in _loot.card_chances:
				if not keys.has(rarity):
					keys.append(rarity)
		else:
			keys = _loot.item_profiles.keys()
	keys.sort_custom(func(a: String, b: String) -> bool:
		var first := _rarity_rank(a.capitalize())
		var second := _rarity_rank(b.capitalize())
		return a < b if first == second else first < second
	)
	_profile.clear()
	for key: String in keys:
		_profile.add_item(key.capitalize())
		_profile.set_item_metadata(_profile.item_count - 1, key)
		if key == preferred:
			_profile.select(_profile.item_count - 1)


func _change_level(_value: float) -> void:
	_refresh_bases()
	_mark_stale()


func _refresh_bases() -> void:
	if _source.get_selected_id() != Runner.Source.GEAR:
		return
	var old_base: Dictionary = _selected_metadata(_base, {})
	_base.clear()
	_base.add_item("Any base")
	_base.set_item_metadata(0, {})
	var sorted_bases: Array[Dictionary] = BaseData.BASES.duplicate()
	sorted_bases.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return String(a.name) < String(b.name))
	for gear_base in sorted_bases:
		if int(gear_base.get("level", 1)) <= int(_level.value):
			_base.add_item(gear_base.name)
			var index := _base.item_count - 1
			_base.set_item_metadata(index, gear_base)
			if gear_base.id == old_base.get("id", ""):
				_base.select(index)


func _new_seed() -> void:
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	_seed.text = str(rng.seed)
	_mark_stale()


func _mark_stale() -> void:
	if _running:
		return
	%Status.text = "Inputs changed. Run again to update the results below." if _run != null else "Run a simulation to see results. The simulator uses saved loot tables."


func _start() -> void:
	if _running:
		return
	for control: SpinBox in [_rolls, _level, _loot_rarity, _offers]:
		if control.get_line_edit().has_focus():
			control.apply()
	var seed_text := _seed.text.strip_edges()
	if seed_text.is_empty():
		_new_seed()
		seed_text = _seed.text
	if not seed_text.is_valid_int() or str(seed_text.to_int()) != seed_text:
		%Status.text = "Enter a signed 64-bit integer without leading zeros, or clear Seed to generate one."
		_seed.grab_focus()
		return
	_loot = ResourceLoader.load(LOOT_PATH, "Resource", ResourceLoader.CACHE_MODE_IGNORE)
	if _loot == null:
		%Status.text = "Could not load the saved loot tables."
		return
	var source := _source.get_selected_id()
	var affixes: Resource
	if source == Runner.Source.MATERIALS:
		affixes = ResourceLoader.load(AFFIX_PATH, "Resource", ResourceLoader.CACHE_MODE_IGNORE)
		if affixes == null:
			%Status.text = "Could not load the saved material records."
			return
	var preferred: String = _selected_metadata(_profile, "normal")
	_refresh_profiles(preferred)
	_refresh_bases()
	_run = Runner.new({
		"source": source, "seed": seed_text.to_int(), "rolls": int(_rolls.value),
		"level": int(_level.value), "profile": _selected_metadata(_profile, "normal"),
		"loot_rarity": _loot_rarity.value, "base": _selected_metadata(_base, {}),
		"offers": int(_offers.value), "collect": %Collect.button_pressed,
		"exclude_starters": %ExcludeStarters.button_pressed,
	}, _loot, affixes)
	_stop_requested = false
	_set_running(true)
	%Results.hide()
	var batch := maxi(1, floori(256.0 / _offers.value)) if source == Runner.Source.MERCHANT else 256
	while _run.completed < _run.requested and not _stop_requested:
		_run.advance(batch)
		%Status.text = "Simulating %d of %d rolls…" % [_run.completed, _run.requested]
		if _run.completed < _run.requested:
			await get_tree().process_frame
			if not is_inside_tree() or is_queued_for_deletion():
				return
	_set_running(false)
	%Status.text = "Stopped. The results include completed rolls only." if _stop_requested else "Simulation complete."
	%Results.show()
	var roll_count := "%d of %d" % [_run.completed, _run.requested] if _stop_requested else str(_run.completed)
	if _run.source == Runner.Source.MERCHANT:
		%Summary.text = "%s stock rolls · %d offers · Seed %s" % [roll_count, _run.outcome_count, seed_text]
	else:
		%Summary.text = "%s rolls · %d drops (%s) · Seed %s" % [
			roll_count, _run.drop_count, _rate(_run.drop_count), seed_text,
		]
	_render_results()
	_reveal_results.call_deferred()


func _reveal_results() -> void:
	if not is_visible_in_tree() or _running:
		return
	%ResultView.grab_focus()
	# Containers need a frame to place rows revealed at the end of the run.
	await get_tree().process_frame
	if is_visible_in_tree() and not _running and %ResultView.has_focus():
		ensure_control_visible(%Results)


func _edit_inputs() -> void:
	_source.grab_focus()
	scroll_vertical = 0


func _set_running(value: bool) -> void:
	_running = value
	for control: BaseButton in [_source, _profile, _base, %NewSeed, %Run, %ExcludeStarters, %Collect]:
		control.disabled = value
	for control: SpinBox in [_rolls, _level, _loot_rarity, _offers]:
		control.editable = not value
	_seed.editable = not value
	%Cancel.visible = value
	if value:
		%Cancel.grab_focus()


func _render_results() -> void:
	if _run == null or _running:
		return
	_table.clear()
	var root := _table.create_item()
	var unit := "offer" if _run.source == Runner.Source.MERCHANT else "roll"
	%ResultView.set_tab_title(0, "Outcomes" if _run.source == Runner.Source.MATERIALS else "Rarity")
	var font_size := _table.get_theme_font_size("font_size")
	_table.set_column_custom_minimum_width(1, font_size * (7 if %ResultView.current_tab == 2 and unit == "offer" else 4))
	_table.set_column_custom_minimum_width(2, font_size * 6)
	match %ResultView.current_tab:
		0:
			_set_titles("Outcome", "Count", "Rate")
			%ResultHelp.text = "Share of all %ss from this run, including attempts with no drop." % unit
			var labels: Array = RARITIES.duplicate()
			if _run.source == Runner.Source.MATERIALS:
				labels = ["Material"]
			if _run.source != Runner.Source.MERCHANT:
				labels.append("No drop")
			for rarity: String in labels:
				var count: int = _run.rarity_counts.get(rarity, 0)
				var row := _add_row(root, rarity, str(count), _rate(count))
				_tint(row, 0, rarity)
		1:
			_set_titles("Drop", "Count", "Rate")
			%ResultHelp.text = "Distinct drops by rarity. Each rate uses all %ss as the denominator." % unit
			var rows := _run.drop_rows.values()
			rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
				if a.count != b.count:
					return a.count > b.count
				if a.name != b.name:
					return a.name < b.name
				return a.rarity < b.rarity
			)
			for result: Dictionary in rows:
				var title := "%s  ·  %s" % [result.name, result.rarity]
				var row := _add_row(root, title, str(result.count), _rate(result.count))
				_tint(row, 0, result.rarity)
			if rows.is_empty():
				_add_row(root, "No drops in this run", "", "")
		2:
			_set_titles("Result", "Roll / offer" if unit == "offer" else "Roll", "Rarity")
			%ResultHelp.text = "First %d of %d outcomes in roll order." % [_run.samples.size(), _run.outcome_count]
			for sample: Dictionary in _run.samples:
				var sequence := "%d / %d" % [sample.roll, sample.offer] if sample.offer > 0 else str(sample.roll)
				var row := _add_row(root, sample.name, sequence, sample.rarity)
				if not sample.detail.is_empty():
					row.set_tooltip_text(0, "%s\n%s" % [sample.name, sample.detail])
				_tint(row, 2, sample.rarity)


func _set_titles(first: String, second: String, third: String) -> void:
	_table.set_column_title(0, first)
	_table.set_column_title(1, second)
	_table.set_column_title(2, third)


func _add_row(root: TreeItem, first: String, second: String, third: String) -> TreeItem:
	var item := _table.create_item(root)
	item.set_text(0, first)
	item.set_tooltip_text(0, first)
	item.set_text(1, second)
	item.set_text(2, third)
	item.set_text_alignment(1, HORIZONTAL_ALIGNMENT_RIGHT)
	item.set_text_alignment(2, HORIZONTAL_ALIGNMENT_RIGHT)
	return item


func _rate(count: int) -> String:
	return "%.2f%%" % (100.0 * float(count) / float(maxi(1, _run.outcome_count)))


func _tint(item: TreeItem, column: int, rarity: String) -> void:
	if Runner.Items.RARITY_COLORS.has(rarity.to_lower()):
		item.set_custom_color(column, Runner.Items.RARITY_COLORS[rarity.to_lower()])


func _rarity_rank(rarity: String) -> int:
	var index := RARITIES.find(rarity)
	return RARITIES.size() if index < 0 else index


func _selected_metadata(control: OptionButton, fallback: Variant) -> Variant:
	if control.selected < 0:
		return fallback
	return control.get_item_metadata(control.selected)
