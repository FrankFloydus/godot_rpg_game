@tool
extends VBoxContainer
## A typed Workbench field, including nested values and external asset references.

const Fields := preload("res://addons/rpg_workbench/workbench_fields.gd")
const Help := preload("res://addons/rpg_workbench/workbench_property_help.gd")
const Preview := preload("res://addons/rpg_workbench/workbench_preview.gd")
const Style := preload("res://addons/rpg_workbench/workbench_style.gd")
const CurveGraph := preload("res://addons/rpg_workbench/workbench_curve_editor.tscn")
const PACKED_TYPES := {
	TYPE_PACKED_BYTE_ARRAY: TYPE_INT, TYPE_PACKED_INT32_ARRAY: TYPE_INT, TYPE_PACKED_INT64_ARRAY: TYPE_INT,
	TYPE_PACKED_FLOAT32_ARRAY: TYPE_FLOAT, TYPE_PACKED_FLOAT64_ARRAY: TYPE_FLOAT,
	TYPE_PACKED_STRING_ARRAY: TYPE_STRING, TYPE_PACKED_VECTOR2_ARRAY: TYPE_VECTOR2,
	TYPE_PACKED_VECTOR3_ARRAY: TYPE_VECTOR3, TYPE_PACKED_VECTOR4_ARRAY: TYPE_VECTOR4,
	TYPE_PACKED_COLOR_ARRAY: TYPE_COLOR,
}
const VECTOR_AXES := {
	TYPE_VECTOR2: ["X", "Y"], TYPE_VECTOR2I: ["X", "Y"],
	TYPE_VECTOR3: ["X", "Y", "Z"], TYPE_VECTOR3I: ["X", "Y", "Z"],
	TYPE_VECTOR4: ["X", "Y", "Z", "W"], TYPE_VECTOR4I: ["X", "Y", "Z", "W"],
	TYPE_QUATERNION: ["X", "Y", "Z", "W"],
}
const INTEGER_VECTORS := [TYPE_VECTOR2I, TYPE_VECTOR3I, TYPE_VECTOR4I]
const VARIANT_CHOICES := {TYPE_FLOAT: "Number", TYPE_INT: "Integer", TYPE_BOOL: "Boolean",
	TYPE_STRING: "Text", TYPE_VECTOR2: "2D vector", TYPE_VECTOR3: "3D vector", TYPE_COLOR: "Color"}
const EMBEDDED_TYPES := ["AbilityCue", "AbilityDelivery", "AbilityImpactAction", "AbilityPresentation",
	"AbilityProjectile", "EffectApplication", "EnemyAbilityBinding", "RPGSoundCue", "LethalImpactProfile"]

var _key: String
var _title: String
var _help: String
var _value: Variant
var _write: Callable
var _descriptor: Dictionary
var _object: Object
var _open_reference: Callable
var _build_properties: Callable
var _ownership: Dictionary[int, bool]
var _refresh_filter: Callable
var _content: VBoxContainer
var _read_only: bool


func build(key: String, title: String, help: String, value: Variant, write: Callable, descriptor: Dictionary,
		object: Object, open_reference: Callable, build_properties: Callable, ownership: Dictionary[int, bool],
		refresh_filter: Callable) -> void:
	_key = key
	_title = title
	_help = help if not help.is_empty() else "Stored value for %s." % title.to_lower()
	_value = value
	_write = write
	_descriptor = descriptor
	_object = object
	_open_reference = open_reference
	_build_properties = build_properties
	_ownership = ownership
	_refresh_filter = refresh_filter
	_read_only = bool(descriptor.get("read_only", false))
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	set_meta(&"workbench_match", "%s %s %s" % [key, title, _help.get_slice("\n", 0)])
	set_meta(&"workbench_property", key)
	tooltip_text = _help
	add_theme_constant_override("separation", 6)
	_render()


func _render() -> void:
	for child: Node in get_children():
		remove_child(child)
		child.queue_free()
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	add_child(row)
	var label := Fields.property_label(_title, _help)
	label.set_meta(&"workbench_property", _key)
	row.add_child(label)
	_content = VBoxContainer.new()
	_content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_content.add_theme_constant_override("separation", 6)
	row.add_child(_content)
	var kind := int(_descriptor.get("type", typeof(_value)))
	var hint := int(_descriptor.get("hint", PROPERTY_HINT_NONE))
	var options: Dictionary = _descriptor.get("choices", {})
	if hint == PROPERTY_HINT_ENUM and options.is_empty():
		options = _enum_choices(kind)
	if not options.is_empty():
		_add_choices(_content, options)
		return
	if kind in VECTOR_AXES:
		_add_vector(kind)
		return
	match kind:
		TYPE_BOOL:
			var check := CheckButton.new()
			check.set_pressed_no_signal(bool(_value))
			check.disabled = _read_only
			check.toggled.connect(_write_value)
			_add_control(_content, check)
		TYPE_INT, TYPE_FLOAT:
			if hint == PROPERTY_HINT_FLAGS:
				_add_flags()
			else:
				var limits := _range()
				var ratio := float(limits.ratio)
				var spin := _number(float(_value), _title, _help, kind == TYPE_INT, limits)
				spin.value_changed.connect(func(next: float) -> void:
					_write_value(roundi(next / ratio) if kind == TYPE_INT else next / ratio))
				_add_control(_content, spin)
		TYPE_STRING, TYPE_STRING_NAME, TYPE_NODE_PATH:
			_add_text(kind, hint)
		TYPE_COLOR:
			_add_color(hint != PROPERTY_HINT_COLOR_NO_ALPHA)
		TYPE_DICTIONARY:
			_add_dictionary()
		TYPE_OBJECT:
			_add_reference()
		_:
			if kind == TYPE_ARRAY or kind in PACKED_TYPES:
				_add_array(kind)
			else:
				_add_text_value(str(_value), _help)


func _add_color(allow_alpha: bool) -> void:
	var picker := ColorPickerButton.new()
	picker.color = _value
	picker.edit_alpha = allow_alpha
	picker.disabled = _read_only
	var scale := EditorInterface.get_editor_scale() if Engine.is_editor_hint() else 1.0
	var extent := roundf(26.0 * scale)
	var swatch := Style.panel(picker.color, Style.BORDER, scale)
	# The tinted style draws the swatch itself. Reserve its full area so the
	# base ColorPickerButton does not overdraw a square inner preview.
	for side: int in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
		swatch.set_content_margin(side, extent * 0.5)
	var hover := swatch.duplicate() as StyleBoxFlat
	hover.border_color = Style.ACCENT
	for state: String in ["normal", "disabled"]:
		picker.add_theme_stylebox_override(state, swatch)
	for state: String in ["hover", "pressed", "hover_pressed"]:
		picker.add_theme_stylebox_override(state, hover)
	picker.add_theme_stylebox_override("focus", Style.panel(Color.TRANSPARENT, Style.FOCUS, scale))
	picker.color_changed.connect(func(color: Color) -> void:
		swatch.bg_color = color
		hover.bg_color = color
		_write_value(color))
	_add_control(_content, picker)
	picker.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	picker.size_flags_vertical = Control.SIZE_SHRINK_CENTER


func _write_value(next: Variant) -> void:
	if not _read_only and _value != next:
		_value = next
		_write.call(next)


func show_numeric_value(value: Variant) -> void:
	_value = value
	var ratio := float(_range().ratio)
	var inputs := _content.find_children("*", "SpinBox", true, false)
	for index in inputs.size():
		var spin := inputs[index] as SpinBox
		var component: Variant = value[index] if typeof(value) in VECTOR_AXES else value
		spin.set_value_no_signal(float(component) * ratio)


func _write_and_render(next: Variant) -> void:
	_write_value(next)
	_render.call_deferred()
	_refresh_filter.call_deferred()


func _enum_choices(kind: int) -> Dictionary:
	var choices := {}
	var option_index := 0
	for token: String in str(_descriptor.get("hint_string", "")).split(",", false):
		var parts := token.split(":", false, 1)
		var label := parts[0].strip_edges()
		if kind == TYPE_INT:
			option_index = int(parts[1]) if parts.size() > 1 else option_index
			choices[option_index] = label.capitalize()
			option_index += 1
		else:
			choices[label] = label.capitalize()
	return choices


func _add_choices(parent: Control, options: Dictionary) -> void:
	var pick := OptionButton.new()
	pick.fit_to_longest_item = false
	pick.disabled = _read_only
	var selected := -1
	for choice: Variant in options:
		var index := pick.item_count
		pick.add_item(options[choice])
		pick.set_item_metadata(index, choice)
		pick.set_item_tooltip(index, "%s\n%s" % [options[choice], _help])
		if choice == _value:
			selected = index
	if selected < 0 and _value != null:
		selected = pick.item_count
		pick.add_item(str(_value).capitalize())
		pick.set_item_metadata(selected, _value)
	pick.select(selected)
	pick.item_selected.connect(func(index: int) -> void:
		var selected_value: Variant = pick.get_item_metadata(index)
		_write_value(StringName(selected_value) if _value is StringName else selected_value))
	_add_control(parent, pick)


func _add_flags() -> void:
	var row := HFlowContainer.new()
	_add_control(_content, row)
	var index := 0
	for option: String in str(_descriptor.get("hint_string", "")).split(",", false):
		var pieces := option.split(":", true, 1)
		var mask := int(pieces[1]) if pieces.size() > 1 else 1 << index
		var check := CheckBox.new()
		check.text = pieces[0].capitalize()
		check.set_pressed_no_signal((int(_value) & mask) == mask)
		check.disabled = _read_only
		Fields.describe_control(check, check.text, _help)
		check.toggled.connect(func(enabled: bool) -> void:
			var flags := int(_value)
			_write_value(flags | mask if enabled else flags & ~mask))
		row.add_child(check)
		index += 1


func _add_text(kind: int, hint: int) -> void:
	if hint == PROPERTY_HINT_MULTILINE_TEXT:
		var text := TextEdit.new()
		text.text = str(_value)
		text.editable = not _read_only
		text.custom_minimum_size.y = 96
		text.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
		text.text_changed.connect(func() -> void: _write_value(text.text))
		_add_control(_content, text)
		return
	var line := LineEdit.new()
	line.text = str(_value)
	line.editable = not _read_only
	if hint == PROPERTY_HINT_PLACEHOLDER_TEXT:
		line.placeholder_text = str(_descriptor.get("hint_string", ""))
	line.text_changed.connect(_write_text.bind(kind))
	_add_control(_content, line)


func _write_text(value: String, kind: int) -> void:
	match kind:
		TYPE_STRING_NAME:
			_write_value(StringName(value))
		TYPE_NODE_PATH:
			_write_value(NodePath(value))
		_:
			_write_value(value)


func _range() -> Dictionary:
	var numbers := {"minimum": null, "maximum": null, "step": 0.01, "unit": "", "ratio": 1.0}
	var hint := int(_descriptor.get("hint", PROPERTY_HINT_NONE))
	if hint == PROPERTY_HINT_RANGE:
		var entries := str(_descriptor.get("hint_string", "")).split(",", false)
		if entries.size() >= 2:
			numbers.minimum = float(entries[0]) if not "or_less" in entries else null
			numbers.maximum = float(entries[1]) if not "or_greater" in entries else null
		if entries.size() >= 3 and entries[2].is_valid_float():
			numbers.step = float(entries[2])
		for item: String in entries:
			if item.begins_with("suffix:"):
				numbers.unit = item.trim_prefix("suffix:")
			elif item == "radians_as_degrees":
				numbers.ratio = 180.0 / PI
				numbers.unit = "°"
	for key: String in ["minimum", "maximum", "step", "unit"]:
		if _descriptor.has(key):
			numbers[key] = _descriptor[key]
	return numbers


func _number(value: float, title: String, help: String, integral: bool, limits: Dictionary) -> SpinBox:
	var number := SpinBox.new()
	var minimum: Variant = limits.minimum
	var maximum: Variant = limits.maximum
	var ratio := float(limits.ratio)
	number.min_value = float(minimum) * ratio if minimum != null else -1.0e9
	number.max_value = float(maximum) * ratio if maximum != null else 1.0e9
	number.allow_lesser = minimum == null
	number.allow_greater = maximum == null
	number.step = 1.0 if integral else float(limits.step) * ratio
	number.suffix = str(limits.unit)
	number.rounded = integral
	number.editable = not _read_only
	number.update_on_text_changed = true
	number.set_value_no_signal(value * ratio)
	Fields.describe_control(number.get_line_edit(), title, help)
	return number


func _add_vector(kind: int) -> void:
	var row := HBoxContainer.new()
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_content.add_child(row)
	var axes: Array = VECTOR_AXES[kind]
	var limits := _range()
	var ratio := float(limits.ratio)
	for index in axes.size():
		var label := "%s %s" % [_title, axes[index]]
		var help := "%s\n%s component." % [_help, axes[index]]
		var spin := _number(float(_value[index]), label, help, kind in INTEGER_VECTORS, limits)
		spin.prefix = axes[index]
		spin.value_changed.connect(func(next: float) -> void:
			var parts: Variant = _value
			parts[index] = roundi(next) if kind in INTEGER_VECTORS else next / ratio
			_write_value(parts))
		_add_control(row, spin, label, help)


func _add_array(kind: int) -> void:
	var array: Variant = _value
	if array.is_empty():
		_add_text_value("No entries", _help)
	var entry := _array_entry(kind)
	for index in array.size():
		var row := HBoxContainer.new()
		_content.add_child(row)
		var help := "%s\nEntry %d." % [_help, index + 1]
		var next_descriptor := entry.duplicate()
		if int(next_descriptor.get("type", TYPE_NIL)) == TYPE_NIL and array[index] != null:
			next_descriptor["type"] = typeof(array[index])
		_nested(row, "%s/%d" % [_key, index], "Entry %d" % (index + 1), help, array[index],
			func(value: Variant) -> void:
				var next: Variant = _value.duplicate()
				next[index] = value
				_write_value(next), next_descriptor)
		if not _read_only:
			row.add_child(_button("Remove", "Remove entry %d from this draft." % (index + 1),
				func() -> void:
					var next: Variant = _value.duplicate()
					next.remove_at(index)
					_write_and_render(next)))
	if not _read_only:
		var entry_kind := int(entry.get("type", TYPE_NIL))
		if entry_kind == TYPE_NIL:
			_add_type_menu("Add entry", "Choose the data type for the new entry.", _append_entry)
		else:
			var accepted_type := str(entry.get("hint_string", ""))
			var button_title: String = {"EffectApplication": "New application", "AbilityImpactAction": "New impact action",
				"AbilityCue": "New phase cue"}.get(accepted_type, "Add entry")
			_content.add_child(_button(button_title, "Append an entry to %s." % _title.to_lower(),
				_append_entry.bind(entry_kind, accepted_type)))


func _array_entry(kind: int) -> Dictionary:
	if kind in PACKED_TYPES:
		return {"type": PACKED_TYPES[kind]}
	var array: Array = _value
	if not array.is_typed():
		return {}
	var script := array.get_typed_script() as Script
	var class_name_hint := script.get_global_name() if script != null else array.get_typed_class_name()
	return {"type": array.get_typed_builtin(), "hint": PROPERTY_HINT_RESOURCE_TYPE if not class_name_hint.is_empty() else PROPERTY_HINT_NONE,
		"hint_string": str(class_name_hint)}


func _append_entry(kind: int, accepted_type := "") -> void:
	var next: Variant = _value.duplicate()
	var value: Variant = _new_resource(accepted_type) if kind == TYPE_OBJECT else _initial_value(kind)
	if value is AbilityCue:
		var event_ids: Array = AbilityCue.Event.values()
		for slot in next:
			if slot is AbilityCue:
				event_ids.erase(slot.event)
		if event_ids.is_empty():
			return
		value.event = event_ids[0]
	next.append(value)
	_write_and_render(next)


func _add_dictionary() -> void:
	var dictionary: Dictionary = _value
	if dictionary.is_empty():
		_add_text_value("No entries", _help)
	for key: Variant in dictionary:
		var title := Help.property_label(str(key))
		var help := Help.field(str(key), _key, &"", _object)
		var row := HBoxContainer.new()
		_content.add_child(row)
		var stable_key := str(key) == "id"
		_nested(row, "%s/%s" % [_key, str(key)], title, help, dictionary[key], func(value: Variant) -> void:
			var next: Dictionary = _value.duplicate()
			next[key] = value
			_write_value(next), {"read_only": stable_key})
		if not _read_only and not stable_key:
			row.add_child(_button("Remove", "Remove the %s entry from this draft." % title,
				func() -> void:
					var next: Dictionary = _value.duplicate()
					next.erase(key)
					_write_and_render(next)))
	if not _read_only:
		_add_dictionary_entry_control(dictionary)


func _add_dictionary_entry_control(dictionary: Dictionary) -> void:
	var key_type := dictionary.get_typed_key_builtin()
	if key_type not in [TYPE_NIL, TYPE_STRING, TYPE_STRING_NAME, TYPE_INT]:
		return
	var row := HBoxContainer.new()
	_content.add_child(row)
	var key := LineEdit.new()
	key.placeholder_text = "New key"
	Fields.describe_control(key, "New key", "Unique key for the entry you want to add to %s." % _title.to_lower())
	key.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(key)
	var warning := Label.new()
	warning.hide()
	warning.text = "Enter a unique key in the expected format."
	warning.tooltip_text = "This draft needs a new, nonempty key. A dictionary cannot contain duplicate keys."
	_content.add_child(warning)
	var append := func(value_type: int) -> void:
		var text := key.text.strip_edges()
		var submitted: Variant = text
		if key_type == TYPE_INT and text.is_valid_int():
			submitted = int(text)
		elif key_type == TYPE_STRING_NAME:
			submitted = StringName(text)
		if text.is_empty() or _value.has(submitted) or (key_type == TYPE_INT and not text.is_valid_int()):
			warning.show()
			key.grab_focus()
			return
		var next: Dictionary = _value.duplicate()
		next[submitted] = _initial_value(value_type)
		_write_and_render(next)
	var value_type := dictionary.get_typed_value_builtin()
	if value_type == TYPE_NIL:
		_add_type_menu("Add entry", "Choose the data type for the value stored at this key.", append, row)
	else:
		row.add_child(_button("Add entry", "Create a value at this key in the current draft.", append.bind(value_type)))


func _nested(parent: Control, key: String, title: String, help: String, value: Variant,
		write: Callable, descriptor: Dictionary) -> void:
	var editor: Control = get_script().new()
	parent.add_child(editor)
	var info := descriptor.duplicate()
	info["read_only"] = _read_only or bool(descriptor.get("read_only", false))
	editor.call("build", key, title, help, value, write, info, _object, _open_reference, _build_properties, _ownership, _refresh_filter)


func _add_type_menu(title: String, help: String, choose: Callable, parent: Control = null) -> void:
	var menu := MenuButton.new()
	menu.text = title
	menu.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	Fields.describe_control(menu, title, help)
	(parent if parent != null else _content).add_child(menu)
	var popup := menu.get_popup()
	for type: int in VARIANT_CHOICES:
		popup.add_item(VARIANT_CHOICES[type], type)
	popup.id_pressed.connect(choose)


func _initial_value(kind: int) -> Variant:
	if kind == TYPE_OBJECT:
		return null
	return type_convert(null, kind)


func _add_reference() -> void:
	var resource := _value as Resource
	var accepted_type := str(_descriptor.get("hint_string", ""))
	var row := VBoxContainer.new()
	_content.add_child(row)
	var path := "" if resource == null or resource.is_built_in() else resource.resource_path
	var display := "None"
	if resource != null:
		display = path.get_file() if not path.is_empty() else resource.resource_name
		if display.is_empty():
			display = _resource_type(resource).capitalize()
	var preview_help := _help if path.is_empty() else _help + "\n" + path
	var name := Label.new()
	name.text = ("Shared · " + display if not path.is_empty() and accepted_type in EMBEDDED_TYPES else display)
	name.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	Fields.describe_control(name, _title, preview_help)
	row.add_child(name)
	var actions := HFlowContainer.new()
	row.add_child(actions)
	if _open_reference.is_valid() and not path.is_empty():
		var title := "Open scene" if resource is PackedScene else "Inspect asset" if resource is AudioStream or resource is Texture2D else "Edit"
		actions.add_child(_button(title,
			"Open the referenced asset in its own editor.", _open_reference.bind(path)))
	if not _read_only:
		actions.add_child(_button("Choose file", "Select a compatible project resource for %s." % _title.to_lower(), _pick_file.bind(accepted_type)))
		if resource != null:
			actions.add_child(_button("Clear", "Clear the reference in this draft.", _write_and_render.bind(null)))
			if not path.is_empty() and accepted_type in EMBEDDED_TYPES:
				actions.add_child(_button("Copy here", "Embed an editable copy here. Assets linked by that record keep their shared references.",
					_copy_reference.bind(resource)))
		elif accepted_type == "Curve":
			actions.add_child(_button("New curve", "Create an editable curve stored inside this draft.", _create_curve))
		elif accepted_type in EMBEDDED_TYPES and not _descriptor.get("has_creator", false):
			actions.add_child(_button("Create here", "Create a %s stored inside the current draft." % _title.to_lower(),
				_create_reference.bind(accepted_type)))
	if resource == null:
		return
	if resource is Curve:
		_add_curve(resource, not path.is_empty())
	elif resource is Texture2D or resource is PackedScene:
		var viewer := Preview.new()
		_content.add_child(viewer)
		if resource is Texture2D:
			viewer.add_icon(resource, "Assigned image")
		else:
			viewer.offer_scene(resource, "Preview scene", true)
	elif resource is AudioStream:
		_add_audio_preview(resource)
	elif path.is_empty() and not _read_only and not _ownership.has(resource.get_instance_id()):
		var owned := _ownership.duplicate()
		owned[resource.get_instance_id()] = true
		_build_properties.call(_content, resource, owned)
	if resource is RPGSoundCue:
		_add_cue_preview(resource)


func _copy_reference(resource: Resource) -> void:
	var copy := resource.duplicate_deep(Resource.DEEP_DUPLICATE_INTERNAL)
	_write_and_render(copy)


func _create_reference(accepted_type: String) -> void:
	var resource := _new_resource(accepted_type)
	if resource != null:
		_write_and_render(resource)


func _new_resource(accepted_type: String) -> Resource:
	if accepted_type not in EMBEDDED_TYPES:
		return null
	for entry: Dictionary in ProjectSettings.get_global_class_list():
		if entry.class != accepted_type:
			continue
		var script := ResourceLoader.load(entry.path) as Script
		if script != null and script.can_instantiate():
			var resource := script.new() as Resource
			if resource is AbilityImpactAction:
				resource.uses_effect_items = true
			return resource
	return null


func _create_curve() -> void:
	var factory: Callable = _descriptor.get("curve_factory", Callable())
	var curve: Curve = factory.call() if factory.is_valid() else Curve.new()
	_write_and_render(curve)


func _add_curve(curve: Curve, external: bool) -> void:
	var details: Array = _descriptor.get("curve_details", ["Offset", "Value", _help])
	var graph := CurveGraph.instantiate()
	graph.configure(details[0], details[1], details[2])
	graph.show_curve(curve)
	graph.set_read_only(_read_only or external)
	graph.curve_committed.connect(_write_value)
	_content.add_child(graph)


func _add_audio_preview(audio: AudioStream) -> void:
	var player := AudioStreamPlayer.new()
	player.stream = audio
	player.volume_db = -12.0
	_content.add_child(player)
	_content.add_child(_button("Preview audio", "Play the assigned clip at a reduced monitoring volume.", player.play))


func _add_cue_preview(cue: RPGSoundCue) -> void:
	var player := AudioStreamPlayer.new()
	_content.add_child(player)
	visibility_changed.connect(func() -> void:
		if not is_visible_in_tree() and is_instance_valid(player):
			player.stop())
	var preview := func() -> void:
		var stream := cue.make_one_shot()
		if stream != null:
			player.stream = stream
			player.volume_db = cue.volume_db - 6.0
			player.play()
	_content.add_child(_button("Audition cue", "Play a variation of this cue with its pitch and gain at reduced monitoring volume.", preview))
	_content.add_child(_button("Stop cue", "Stop the current Workbench preview.", player.stop))


func _resource_type(resource: Resource) -> String:
	var script := resource.get_script() as Script
	return str(script.get_global_name()) if script != null and not script.get_global_name().is_empty() else resource.get_class()


func _pick_file(accepted_type: String) -> void:
	var dialog := FileDialog.new()
	dialog.title = "Choose " + _title.to_lower()
	dialog.access = FileDialog.ACCESS_RESOURCES
	dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	match accepted_type:
		"Texture2D": dialog.filters = PackedStringArray(["*.png, *.jpg, *.jpeg, *.tga, *.webp, *.svg, *.tres ; Images"])
		"PackedScene": dialog.filters = PackedStringArray(["*.tscn, *.scn, *.glb, *.gltf ; Scenes"])
		"AudioStream": dialog.filters = PackedStringArray(["*.wav, *.ogg, *.mp3, *.tres ; Audio clips"])
		_: dialog.filters = PackedStringArray(["*.tres, *.res ; Resources"])
	add_child(dialog)
	if _value is Resource and _value.resource_path.begins_with("res://") and not _value.is_built_in():
		dialog.current_path = _value.resource_path
	dialog.file_selected.connect(func(path: String) -> void:
		var selected := ResourceLoader.load(path)
		if selected != null and _matches_type(selected, accepted_type):
			_write_and_render(selected)
		else:
			_add_text_value("Choose a %s resource." % accepted_type, _help)
		dialog.queue_free())
	dialog.canceled.connect(dialog.queue_free)
	dialog.popup_centered_ratio(0.65)


func _matches_type(resource: Resource, accepted_type: String) -> bool:
	if accepted_type.is_empty() or resource.is_class(accepted_type):
		return true
	var script := resource.get_script() as Script
	while script != null:
		if script.get_global_name() == accepted_type:
			return true
		script = script.get_base_script()
	return false


func _add_text_value(value: String, help: String) -> void:
	var label := Label.new()
	label.text = value
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	label.theme_type_variation = &"WorkbenchMuted"
	_add_control(_content, label, _title, help)


func _add_control(parent: Control, control: Control, title := "", help := "") -> void:
	Fields.describe_control(control, _title if title.is_empty() else title, _help if help.is_empty() else help)
	control.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	control.set_meta(&"workbench_property", _key)
	control.set_meta(&"workbench_filter_leaf", true)
	parent.add_child(control)


func _button(title: String, help: String, pressed: Callable) -> Button:
	var button := Button.new()
	button.text = title
	button.theme_type_variation = &"WorkbenchQuiet"
	button.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	Fields.describe_control(button, title, help)
	button.pressed.connect(pressed)
	return button
