@tool
extends EditorProperty

const Schema := preload("res://addons/rpg_workbench/workbench_ability_schema.gd")
const Fields := preload("res://addons/rpg_workbench/workbench_fields.gd")
const Footprint := preload("res://addons/rpg_workbench/workbench_footprint.gd")

var _controls := {}
var _options := {}
var _profile_fields := VBoxContainer.new()
var _footprint: Control
var _shown_keys: Array[String] = []
var _select: OptionButton
var _updating := false
var _fixed_footprint := false
var _gravefall := false


func configure_profile(fixed_footprint: bool, gravefall := false) -> void:
	_fixed_footprint = fixed_footprint
	_gravefall = gravefall
	_profile_fields.add_theme_constant_override("separation", _scaled(14.0))
	add_child(_profile_fields)
	set_bottom_editor(_profile_fields)


func configure_choice(options: Dictionary, help: String) -> void:
	_options = options.duplicate()
	_select = _make_select(_options, help)
	Fields.describe_control(_select, "", help)
	_select.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_select.item_selected.connect(func(index: int) -> void:
		emit_changed(get_edited_property(), _select.get_item_metadata(index)))
	add_child(_select)
	add_focusable(_select)


func _update_property() -> void:
	var object := get_edited_object()
	if object == null:
		return
	var value: Variant = object.get(get_edited_property())
	if _select != null:
		_select.accessibility_name = str(get_edited_property()).get_file().capitalize()
		_select_value(_select, str(value))
		return
	if value is Dictionary:
		_update_profile(value)


func _update_profile(profile: Dictionary) -> void:
	var keys := Schema.keys(profile, _gravefall)
	if keys != _shown_keys:
		_shown_keys = keys
		_rebuild_profile(profile)
	_updating = true
	for key: String in keys:
		var control: Control = _controls.get(key)
		var current: Variant = profile.get(key, _default_value(key))
		if control is SpinBox:
			control.set_value_no_signal(float(current))
		elif control is CheckButton:
			control.set_pressed_no_signal(bool(current))
		elif control is OptionButton:
			_select_value(control, str(current))
		elif control is LineEdit:
			control.text = str(current)
		elif control is HBoxContainer and current is Vector2:
			control.get_child(0).set_value_no_signal(current.x)
			control.get_child(1).set_value_no_signal(current.y)
		elif control is Label:
			control.text = str(current)
	_updating = false
	if _footprint != null:
		_footprint.show_profile(profile)


func _rebuild_profile(profile: Dictionary) -> void:
	for child in _profile_fields.get_children():
		_profile_fields.remove_child(child)
		child.queue_free()
	_controls.clear()
	var shape_fields := Schema.shape_fields(profile, _gravefall)
	var targeting: Array[String] = []
	var shape: Array[String] = []
	var ability: Array[String] = []
	for key: String in _shown_keys:
		if key in ["shape", "start", "floor_warning"]:
			targeting.append(key)
		elif key in shape_fields:
			shape.append(key)
		else:
			ability.append(key)
	_add_group("Targeting", targeting, profile)
	_footprint = Footprint.new()
	_profile_fields.add_child(_footprint)
	_add_group("Shape dimensions", shape, profile)
	_add_group("Ability behavior", ability, profile)


func _add_group(heading: String, keys: Array[String], profile: Dictionary) -> void:
	if keys.is_empty():
		return
	var group := VBoxContainer.new()
	group.add_theme_constant_override("separation", _scaled(8.0))
	var header := Label.new()
	header.text = heading
	header.add_theme_font_size_override("font_size", _scaled(14.0))
	_profile_fields.add_child(group)
	group.add_child(header)
	for key: String in keys:
		_add_profile_field(group, key, profile)


func _add_profile_field(group: VBoxContainer, key: String, profile: Dictionary) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", _scaled(12.0))
	group.add_child(row)
	var field := Schema.field(key, _gravefall)
	var title: String = field[0] if not field.is_empty() else key.capitalize()
	var help := Schema.field_help(key, _gravefall)
	var control: Control
	match key:
		"shape", "floor_warning", "projectile_style":
			var choices := Schema.PROJECTILE_STYLES
			if key == "shape":
				title = "Hit shape"
				choices = Schema.SHAPES
			elif key == "floor_warning":
				title = "Floor warning"
				choices = Schema.WARNINGS
			var fixed := key == "shape" and _fixed_footprint
			if fixed:
				help = "This ability defines the shape. Adjust the shape's dimensions in the fields below."
			var choice := _make_select(choices, help)
			choice.disabled = fixed
			choice.item_selected.connect(func(index: int) -> void: _edit(key, choice.get_item_metadata(index)))
			control = choice
		_:
			control = _value_editor(key, profile.get(key, _default_value(key)), field, title, help)
	var label := Fields.property_label(title, help)
	label.custom_minimum_size.x = _scaled(92.0)
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.set_meta(&"workbench_property", key)
	row.add_child(label)
	Fields.describe_control(control, title, help)
	control.set_meta(&"workbench_property", key)
	control.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if control is SpinBox or control is CheckButton:
		control.custom_minimum_size.x = _scaled(108.0) if control is SpinBox else 0.0
		control.size_flags_horizontal = Control.SIZE_EXPAND | Control.SIZE_SHRINK_END
	row.add_child(control)
	_controls[key] = control


func _value_editor(key: String, value: Variant, field: Array, title: String, help: String) -> Control:
	if value is bool:
		var flag := CheckButton.new()
		flag.toggled.connect(func(next: bool) -> void: _edit(key, next))
		return flag
	if value is int or value is float:
		var integral := value is int or not field.is_empty() and field[3] is int
		var spin := _number_editor(field, title, help, integral)
		spin.value_changed.connect(func(next: float) -> void: _edit(key, roundi(next) if integral else next))
		return spin
	if value is Vector2:
		var pair := HBoxContainer.new()
		for axis: String in ["X", "Y"]:
			var component := _number_editor(field, "%s %s" % [title, axis], help)
			component.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			pair.add_child(component)
		var x := pair.get_child(0) as SpinBox
		var y := pair.get_child(1) as SpinBox
		var change := func(_next: float) -> void: _edit(key, Vector2(x.value, y.value))
		x.value_changed.connect(change)
		y.value_changed.connect(change)
		return pair
	if value is String or value is StringName:
		var line := LineEdit.new()
		line.text_changed.connect(func(next: String) -> void: _edit(key, next))
		return line
	var unsupported := Label.new()
	unsupported.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	unsupported.mouse_filter = Control.MOUSE_FILTER_PASS
	return unsupported


func _number_editor(field: Array, title: String, help: String, integral := false) -> SpinBox:
	var spin := SpinBox.new()
	var min_value: Variant = field[6] if field.size() > 6 else (null if field.is_empty() else 0.0)
	var max_value: Variant = field[5] if field.size() > 5 else (null if field.is_empty() else 1000.0)
	spin.min_value = 0.0 if min_value == null else float(min_value)
	spin.max_value = 1000.0 if max_value == null else float(max_value)
	spin.allow_lesser = min_value == null
	spin.allow_greater = max_value == null
	spin.step = 1.0 if integral else (field[4] if field.size() > 4 else 0.01)
	spin.rounded = integral
	spin.suffix = field[2] if field.size() > 2 else ""
	spin.update_on_text_changed = true
	Fields.describe_control(spin.get_line_edit(), title, help)
	return spin


func _edit(key: String, value: Variant) -> void:
	if _updating:
		return
	var current: Dictionary = get_edited_object().get(get_edited_property())
	var next := current.duplicate(true)
	if key in ["shape", "floor_warning"] and value is String and value.is_empty():
		next.erase(key)
	elif current.get(key) is StringName and value is String:
		next[key] = StringName(value)
	else:
		next[key] = value
	if key == "shape":
		for old_key: String in Schema.SHAPE_FIELDS.get(str(current.get("shape", "")), []):
			if old_key not in Schema.SHAPE_FIELDS.get(value, []):
				next.erase(old_key)
		for new_key: String in Schema.SHAPE_FIELDS.get(value, []):
			if not next.has(new_key):
				next[new_key] = _default_value(new_key)
	emit_changed(get_edited_property(), next)
	if key == "shape":
		_update_profile.call_deferred(next)
	elif _footprint != null:
		_footprint.show_profile(next)


func _default_value(key: String) -> Variant:
	var field := Schema.field(key, _gravefall)
	return field[3] if not field.is_empty() else ""


func _make_select(options: Dictionary, help: String) -> OptionButton:
	var button := OptionButton.new()
	button.tooltip_text = help
	button.fit_to_longest_item = false
	for value: String in options:
		button.add_item(options[value])
		button.set_item_metadata(button.item_count - 1, value)
	return button


func _select_value(choice: OptionButton, value: String) -> void:
	for index in choice.item_count:
		if choice.get_item_metadata(index) == value:
			choice.select(index)
			return
	choice.add_item(value.capitalize())
	choice.set_item_metadata(choice.item_count - 1, value)
	choice.select(choice.item_count - 1)


func _scaled(amount: float) -> int:
	return roundi(amount * EditorInterface.get_editor_scale())
