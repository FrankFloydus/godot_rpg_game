@tool
extends VBoxContainer
## Edits the ordered applications belonging to one record and links shared Magic Effects.

const Catalog := preload("res://addons/rpg_workbench/workbench_catalog.gd")
const Picker := preload("res://addons/rpg_workbench/workbench_quick_find.tscn")
const Style := preload("res://addons/rpg_workbench/workbench_style.gd")
const RESOURCE_FORM := "res://addons/rpg_workbench/workbench_resource_form.gd"

@onready var _table: Tree = %Items
@onready var _properties: VBoxContainer = %Properties
@onready var _add_effect: Button = %AddEffect
@onready var _choose_effect: Button = %ChooseEffect
@onready var _open_effect: Button = %OpenEffect

var _items: Array[EffectApplication] = []
var _write: Callable
var _changed: Callable
var _open_reference: Callable
var _is_compatible: Callable
var _application_owner: Object
var _read_only := false
var _selected := -1
var _focused: EffectApplication
var _form: Control
var _picker: PopupPanel
var _editing_local_effect := false


func _ready() -> void:
	_table.set_column_title(0, "Magic Effect")
	_table.set_column_title(1, "Magnitude")
	_table.set_column_title(2, "Duration")
	_table.set_column_title(3, "Area")
	_table.set_column_title(4, "Conditions")
	_table.set_column_title_alignment(0, HORIZONTAL_ALIGNMENT_LEFT)
	_table.set_column_title_alignment(4, HORIZONTAL_ALIGNMENT_LEFT)
	_table.set_column_expand_ratio(0, 3)
	_table.set_column_expand_ratio(1, 2)
	_table.set_column_expand_ratio(4, 2)
	_table.item_selected.connect(_select)
	_table.item_activated.connect(_open_selected_effect)
	_add_effect.pressed.connect(_pick_effect.bind(-1))
	_choose_effect.pressed.connect(func() -> void: _pick_effect(_selected))
	_open_effect.pressed.connect(_open_selected_effect)
	%MoveUp.pressed.connect(_move.bind(-1))
	%MoveDown.pressed.connect(_move.bind(1))
	%RemoveEffect.pressed.connect(_remove)
	%Problem.add_theme_color_override("font_color", Style.ERROR)
	if _write.is_valid():
		_show_items()


func build(entries: Array[EffectApplication], write: Callable, changed: Callable,
		open_reference: Callable, read_only := false, is_compatible := Callable(),
		application_owner: Object = null) -> void:
	_items = entries
	_write = write
	_changed = changed
	_open_reference = open_reference
	_read_only = read_only
	_is_compatible = is_compatible
	_application_owner = application_owner
	_selected = 0 if not _items.is_empty() else -1
	if is_node_ready():
		_show_items()


func _show_items() -> void:
	_add_effect.disabled = _read_only
	_render()


func _render() -> void:
	_table.clear()
	_table.visible = not _items.is_empty()
	_table.custom_minimum_size.y = minf(145, 39 + 31 * _items.size())
	%Empty.visible = _items.is_empty()
	var root := _table.create_item()
	for index in _items.size():
		var row := _table.create_item(root)
		row.set_metadata(0, index)
		_fill_row(row, _items[index])
		if index == _selected:
			row.select(0)
	_render_details()


func _fill_row(row: TreeItem, item: EffectApplication) -> void:
	var effect := item.effect if item != null else null
	var caption := _effect_label(effect) if effect != null else "Select a Magic Effect"
	row.set_text(0, caption)
	row.set_tooltip_text(0, _effect_hint(effect) if effect != null else "Choose the shared Magic Effect for this application.")
	if item == null or effect == null:
		return
	row.set_text(1, _magnitude_summary(item))
	row.set_text_alignment(1, HORIZONTAL_ALIGNMENT_CENTER)
	var magnitude_help := "Strength or count for this application. The meaning depends on its Magic Effect archetype."
	if effect.archetype == EffectDefinition.Archetype.DAMAGE:
		magnitude_help = "Flat damage plus any scaling before defenses or level difference."
		if _application_owner is AbilityDefinition and _application_owner.delivery_kind() == AbilityDelivery.Kind.TARGET_BEAM:
			magnitude_help = "Damage per second of channeling before defenses or level difference."
		elif _application_owner is AbilityImpactAction:
			magnitude_help = "Flat damage plus a multiplier of the primary hit's base damage."
	row.set_tooltip_text(1, magnitude_help)
	var duration := item.resolved_duration()
	row.set_text(2, "%s s" % _number(duration) if _supports_duration(effect) else "—")
	row.set_text_alignment(2, HORIZONTAL_ALIGNMENT_CENTER)
	row.set_tooltip_text(2, "Effective duration in seconds for timed applications.")
	row.set_text(3, "%s m" % _number(item.area) if _supports_area(effect) and item.area > 0 else "—")
	row.set_text_alignment(3, HORIZONTAL_ALIGNMENT_CENTER)
	row.set_tooltip_text(3, "Radius in meters for effects that support an area.")
	var conditions := _condition_labels(item)
	row.set_text(4, ", ".join(conditions) if not conditions.is_empty() else "Always")
	var conditions_help := (
		"This application requires %s." % ", ".join(conditions)
		if not conditions.is_empty() else "This application has no extra conditions."
	)
	row.set_tooltip_text(4, conditions_help)


func _render_details() -> void:
	for child in _properties.get_children():
		_properties.remove_child(child)
		child.queue_free()
	_form = null
	_focused = null
	_editing_local_effect = false
	%Detail.visible = _selected >= 0
	if _selected < 0:
		return
	var item := _items[_selected]
	if item != null:
		_focused = item if item.is_built_in() else item.duplicate(false) as EffectApplication
		if _focused != item and _focused.effect != null and _focused.effect.is_built_in():
			_focused.effect = _focused.effect.duplicate(false) as EffectDefinition
	_update_actions()
	if _focused != null and not _read_only:
		_form = load(RESOURCE_FORM).new()
		_properties.add_child(_form)
		_form.call("build", _focused, _detail_changed, _open_reference, _detail_exclusions(), _application_owner)


func _detail_exclusions() -> PackedStringArray:
	var excluded := PackedStringArray(["effect"])
	var uses_delivery := _application_owner is AbilityDefinition or _application_owner is AbilityImpactAction
	var effect := _focused.effect
	if effect == null:
		return excluded
	if not _supports_duration(effect):
		excluded.append("duration")
	if not _supports_area(effect):
		excluded.append("area")
	if uses_delivery:
		excluded.append("lethal_impact")
	if _application_owner is AbilityImpactAction:
		excluded.append("weapon_damage_multiplier")
	if uses_delivery and effect.archetype != EffectDefinition.Archetype.STATUS:
		excluded.append_array(["override_chance", "chance", "minimum_caster_level",
			"damaging_hit_only", "physical_only", "target_condition", "condition_effect"])
	elif _application_owner is CardDefinition:
		excluded.append("caster_damage_multiplier")
		if not _targets_hostile(effect):
			excluded.append_array(["damaging_hit_only", "physical_only"])
	return excluded


func _supports_area(effect: EffectDefinition) -> bool:
	if _application_owner is CardDefinition:
		return _targets_hostile(effect)
	return effect.archetype == EffectDefinition.Archetype.STATUS


static func _supports_duration(effect: EffectDefinition) -> bool:
	return effect.archetype in [EffectDefinition.Archetype.STATUS, EffectDefinition.Archetype.SUMMON_ACTORS,
		EffectDefinition.Archetype.DAMAGE_REDUCTION, EffectDefinition.Archetype.WEAPON_DAMAGE_BONUS]


static func _targets_hostile(effect: EffectDefinition) -> bool:
	return (
		effect.archetype in [EffectDefinition.Archetype.DAMAGE, EffectDefinition.Archetype.STUN_BUILDUP]
		or (effect.archetype == EffectDefinition.Archetype.STATUS and not effect.beneficial)
	)


func _update_actions() -> void:
	var item := _items[_selected]
	var effect := item.effect if item != null else null
	_choose_effect.disabled = _read_only
	_open_effect.disabled = (
		effect == null
		or (_read_only and effect.is_built_in())
		or (not effect.is_built_in() and not _open_reference.is_valid())
	)
	if _editing_local_effect:
		_open_effect.text = "Back to application"
		_open_effect.tooltip_text = "Return to the parameters for this application."
	elif effect != null and effect.is_built_in():
		_open_effect.text = "Edit local effect"
		_open_effect.tooltip_text = "Open the Magic Effect owned by this application."
	else:
		_open_effect.text = "Edit shared effect"
		_open_effect.tooltip_text = "Open the shared Magic Effect. Changes affect every application that references it."
	%MoveUp.disabled = _read_only or _selected <= 0
	%MoveDown.disabled = _read_only or _selected >= _items.size() - 1
	%RemoveEffect.disabled = _read_only
	%Ownership.text = "Parameters for this use · %s" % (
		"Local Magic Effect" if effect != null and effect.is_built_in() else "Shared Magic Effect")
	%Ownership.tooltip_text = "Edit the fields below to change this application only. Open the Magic Effect to edit the definition."
	var problem := item.validation_error() if item != null else "Choose a Magic Effect to complete this application."
	%Problem.visible = not problem.is_empty()
	%Problem.text = problem


func _select() -> void:
	var selected := _table.get_selected()
	if selected != null:
		_selected = int(selected.get_metadata(0))
		_render_details()


func _detail_changed() -> void:
	if _selected < 0 or _focused == null:
		return
	if _focused != _items[_selected]:
		var next := _items.duplicate()
		next[_selected] = _focused
		_items = next
		_write.call(_items)
	else:
		_changed.call()
	var row := _table.get_selected()
	if row != null:
		_fill_row(row, _focused)
	_update_actions()


func _pick_effect(index: int) -> void:
	if _read_only:
		return
	if _picker == null:
		_picker = Picker.instantiate()
		add_child(_picker)
		_picker.theme = get_window().theme
		_picker.call("configure", EditorInterface.get_editor_scale() if Engine.is_editor_hint() else 1.0)
		_picker.get_node("%Query").placeholder_text = "Find a Magic Effect by name or ID"
	var options: Array[Dictionary] = []
	for path: String in Catalog.effect_paths():
		var effect := ResourceLoader.load(path) as EffectDefinition
		if effect == null or effect.id.is_empty() or (_is_compatible.is_valid() and not _is_compatible.call(effect)):
			continue
		options.append({
			"label": _effect_label(effect), "detail": str(effect.id), "group": "Magic Effects",
			"keywords": _effect_hint(effect), "nearby": true, "action": _use_effect.bind(index, effect),
		})
	options.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return str(a.label).naturalnocasecmp_to(str(b.label)) < 0)
	var context := "Add effect item" if index < 0 else "Change Magic Effect"
	_picker.call("open", context, options, Vector2i(610, 520), get_viewport().gui_get_focus_owner())


func _use_effect(index: int, effect: EffectDefinition) -> void:
	if _read_only or index >= _items.size():
		return
	var next := _items.duplicate()
	var item := EffectApplication.new()
	if effect.archetype != EffectDefinition.Archetype.STATUS:
		item.magnitude = 0.0
	if effect.archetype in [EffectDefinition.Archetype.WEAPON_DAMAGE_BONUS,
			EffectDefinition.Archetype.DAMAGE_REDUCTION, EffectDefinition.Archetype.SUMMON_ACTORS]:
		item.duration = 10.0
	if effect.archetype == EffectDefinition.Archetype.SUMMON_ACTORS:
		item.magnitude = 1.0
	if index >= 0 and index < next.size() and next[index] != null:
		var previous: EffectApplication = next[index]
		if previous.effect != null and previous.effect.archetype == effect.archetype:
			item = previous.duplicate(false) as EffectApplication
	item.effect = effect
	if index < 0:
		next.append(item)
		_selected = next.size() - 1
	else:
		next[index] = item
	_save_items(next)


func _open_selected_effect() -> void:
	if _selected < 0 or _items[_selected] == null or _items[_selected].effect == null:
		return
	var effect := _items[_selected].effect
	if not effect.is_built_in():
		if _open_reference.is_valid():
			_open_reference.call(effect.resource_path)
		return
	if _read_only or _form == null:
		return
	if _editing_local_effect:
		_render_details()
		return
	_editing_local_effect = true
	_form.call("build", _focused.effect, _detail_changed, _open_reference, PackedStringArray(), _application_owner)
	_update_actions()


func _move(delta: int) -> void:
	var destination := _selected + delta
	if _read_only or _selected < 0 or destination < 0 or destination >= _items.size():
		return
	var next := _items.duplicate()
	var item: EffectApplication = next[_selected]
	next.remove_at(_selected)
	next.insert(destination, item)
	_selected = destination
	_save_items(next)


func _remove() -> void:
	if _read_only or _selected < 0:
		return
	var next := _items.duplicate()
	next.remove_at(_selected)
	_selected = mini(_selected, next.size() - 1)
	_save_items(next)


func _save_items(next: Array[EffectApplication]) -> void:
	_items = next
	_write.call(next)
	_render()


static func _effect_label(effect: EffectDefinition) -> String:
	return effect.display_name if not effect.display_name.is_empty() else str(effect.id)


static func _effect_hint(effect: EffectDefinition) -> String:
	return "%s · %s · %s" % [_effect_label(effect), effect.id, effect.resource_path]


static func _condition_labels(item: EffectApplication) -> PackedStringArray:
	var labels := PackedStringArray()
	if item.resolved_chance() < 100:
		labels.append("%s%% chance" % _number(item.resolved_chance()))
	if item.minimum_caster_level > 1:
		labels.append("Lvl %d+" % item.minimum_caster_level)
	if item.damaging_hit_only:
		labels.append("damaging hit")
	if item.physical_only:
		labels.append("physical hit")
	if item.target_condition != EffectApplication.TargetCondition.ALWAYS:
		var title := _effect_label(item.condition_effect) if item.condition_effect != null else "a selected status"
		labels.append(("Has %s" if item.target_condition == EffectApplication.TargetCondition.HAS_EFFECT
			else "Missing %s") % title)
	return labels


func _magnitude_summary(item: EffectApplication) -> String:
	if not item.has_explicit_magnitude():
		return "Inherit"
	if item.effect.archetype != EffectDefinition.Archetype.DAMAGE:
		return _number(item.magnitude)
	var parts := PackedStringArray()
	if item.magnitude != 0.0:
		parts.append(_number(item.magnitude))
	if item.caster_damage_multiplier > 0.0:
		var source := "primary hit" if _application_owner is AbilityImpactAction else "caster"
		parts.append("%s× %s" % [_number(item.caster_damage_multiplier), source])
	if item.weapon_damage_multiplier > 0.0:
		parts.append("%s× weapon" % _number(item.weapon_damage_multiplier))
	return " + ".join(parts) if not parts.is_empty() else "0"


static func _number(value: float) -> String:
	return str(roundi(value)) if is_equal_approx(value, roundf(value)) else String.num(value, 3)
