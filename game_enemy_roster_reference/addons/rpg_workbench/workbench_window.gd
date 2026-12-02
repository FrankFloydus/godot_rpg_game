@tool
extends Window
## Browse runtime records, edit a draft, and save it back to its owning resource.

const Layout := preload("res://addons/rpg_workbench/workbench_layout.tscn")
const QuickFind := preload("res://addons/rpg_workbench/workbench_quick_find.tscn")
const Style := preload("res://addons/rpg_workbench/workbench_style.gd")
const PropertyHelp := preload("res://addons/rpg_workbench/workbench_property_help.gd")
const ResourceForm := preload("res://addons/rpg_workbench/workbench_resource_form.gd")
const ReferenceEditor := preload("res://addons/rpg_workbench/workbench_reference_editor.tscn")
const EnemyRecord := preload("res://addons/rpg_workbench/workbench_enemy_record.tscn")
const EnemyLinks := preload("res://addons/rpg_workbench/workbench_enemy_record.gd")
const AbilitySchema := preload("res://addons/rpg_workbench/workbench_ability_schema.gd")

const Catalog := preload("res://addons/rpg_workbench/workbench_catalog.gd")
const Fields := preload("res://addons/rpg_workbench/workbench_fields.gd")
const Validation := preload("res://addons/rpg_workbench/workbench_validation.gd")
const Preview := preload("res://addons/rpg_workbench/workbench_preview.gd")
const WeaponTiming := preload("res://addons/rpg_workbench/workbench_weapon_timing.gd")
const WeaponHitShake := preload("res://addons/rpg_workbench/workbench_hit_shake.gd")
const ItemArt := preload("res://shared/ui/items/item_art.gd")
const HeldModels := preload("res://script/items/held_item_models.gd")
const CardFace := preload("res://shared/ui/cards/card_face.gd")
const InventoryAppearance := preload("res://shared/ui/inventory/inventory_appearance_preview.gd")

var _layout: PanelContainer
var _quick_find: PopupPanel
var _categories: Tree
var _records: Tree
var _search: LineEdit
var _record_heading: Label
var _details_heading: Label
var _source_label: Label
var _status: Label
var _draft_status: Label
var _breadcrumb: Label
var _record_count: Label
var _scene_button: Button
var _browser_toggle: Button
var _tabs: HBoxContainer
var _last_tabs: Dictionary[String, int] = {}
var _sections_by_id: Dictionary[String, TreeItem] = {}
var _section_rebuild := false
var _record_rebuild := false
var _single_record := false
var _record_index: Array[Dictionary] = []
var _save_button: Button
var _reload_button: Button
var _review: ConfirmationDialog
var _property_filter: LineEdit
var _property_toolbar: HBoxContainer
var _resource_form: ResourceForm
var _linked_form: ResourceForm
var _inventory_appearance: InventoryAppearance
var _fields_scroll: ScrollContainer
var _field_panel: VBoxContainer
var _category: Dictionary = {}
var _record: Dictionary = {}
var _linked: Window
var _linked_path := ""
var _linked_context := ""
var _linked_history := PackedStringArray()
var _linked_review: ConfirmationDialog
var _resume_linked_editor := false
var _drafts: Dictionary[String, Resource] = {}
var _hashes: Dictionary[String, String] = {}
var _modified: Dictionary[String, bool] = {}
var _hit_shake_state: Dictionary = {}


func _ready() -> void:
	title = "RPG Workbench"
	theme = Style.build(EditorInterface.get_editor_theme(), EditorInterface.get_editor_scale())
	min_size = Vector2i(_scaled(760), _scaled(510))
	transient = true
	close_requested.connect(hide)
	_build_interface()
	_build_categories()
	_autosize_browsers()
	size_changed.connect(_autosize_browsers)
	visibility_changed.connect(_restore_linked_editor)


func _build_interface() -> void:
	_layout = Layout.instantiate()
	add_child(_layout)
	_categories = _layout.get_node("%Sections")
	_records = _layout.get_node("%Records")
	_search = _layout.get_node("%RecordFilter")
	_record_heading = _layout.get_node("%RecordHeading")
	_details_heading = _layout.get_node("%DetailHeading")
	_source_label = _layout.get_node("%SourceLabel")
	_status = _layout.get_node("%Status")
	_draft_status = _layout.get_node("%DraftStatus")
	_breadcrumb = _layout.get_node("%Breadcrumb")
	_record_count = _layout.get_node("%RecordCount")
	_scene_button = _layout.get_node("%OpenScene")
	_tabs = _layout.get_node("%DetailTabs")
	_fields_scroll = _layout.get_node("%FieldsScroll")
	_field_panel = _layout.get_node("%Fields")
	_save_button = _layout.get_node("%SaveButton")
	_reload_button = _layout.get_node("%ReloadButton")
	_browser_toggle = _layout.get_node("%BrowserToggle")
	_save_button.theme_type_variation = &"WorkbenchPrimary"
	_save_button.pressed.connect(_save_active_source)
	_reload_button.pressed.connect(_request_reload)
	_scene_button.pressed.connect(_open_current_scene)
	_browser_toggle.toggled.connect(_set_browsers_visible)
	var command_button: Button = _layout.get_node("%CommandButton")
	command_button.pressed.connect(_open_quick_find)
	_categories.item_selected.connect(_on_category_selected)
	_records.item_selected.connect(_on_record_selected)
	_records.item_activated.connect(_edit_selected_record)
	_search.text_changed.connect(func(_text: String) -> void: _refresh_records(false))
	_search.text_submitted.connect(func(_text: String) -> void: _records.grab_focus())
	var details: VBoxContainer = _layout.get_node("%Details")
	_inventory_appearance = InventoryAppearance.new()
	_inventory_appearance.hide()
	details.add_child(_inventory_appearance)
	details.move_child(_inventory_appearance, _fields_scroll.get_index())
	_property_filter = _layout.get_node("%PropertyFilter")
	_property_toolbar = _layout.get_node("%PropertyToolbar")
	_property_filter.text_changed.connect(_filter_properties)
	_layout.get_node("%ExpandProperties").pressed.connect(_set_property_sections.bind(true))
	_layout.get_node("%CollapseProperties").pressed.connect(_set_property_sections.bind(false))
	_quick_find = QuickFind.instantiate()
	add_child(_quick_find)
	_quick_find.theme = theme
	_quick_find.configure(EditorInterface.get_editor_scale())
	_review = ConfirmationDialog.new()
	_review.title = "Reload source"
	_review.ok_button_text = "Discard draft and reload"
	_review.confirmed.connect(_reload_active_source)
	add_child(_review)
	_build_linked_editor()
	_style_layout()
	_on_record_selected()


func _style_layout() -> void:
	for spec: Array in [["BarInset", 12, 6], ["SectionInset", 9, 12],
			["RecordInset", 9, 12], ["DetailInset", 19, 12], ["FooterInset", 13, 5]]:
		Style.inset(_layout.get_node("%" + spec[0]), _scaled(spec[1]), _scaled(spec[2]))
	for name_key: String in ["SectionLabel", "RecordCount", "SourceLabel", "Breadcrumb", "Status"]:
		var label: Label = _layout.get_node("%" + name_key)
		label.add_theme_color_override("font_color", Style.MUTED)
		label.add_theme_font_size_override("font_size", _scaled(12 if name_key != "Breadcrumb" else 14))
	_details_heading.add_theme_font_size_override("font_size", _scaled(22))
	_record_heading.add_theme_font_size_override("font_size", _scaled(15))
	_categories.add_theme_font_size_override("font_size", _scaled(12))
	_categories.add_theme_constant_override("item_margin", _scaled(8))
	_field_panel.add_theme_constant_override("separation", _scaled(13))
	_layout.get_node("Stack").add_theme_constant_override("separation", 0)
	_layout.get_node("%Body").add_theme_constant_override("separation", 0)
	_layout.get_node("%Details").add_theme_constant_override("separation", _scaled(7))
	_layout.get_node("%TopBar").add_theme_constant_override("separation", _scaled(8))
	if theme.has_icon("Search", "EditorIcons"):
		_search.right_icon = theme.get_icon("Search", "EditorIcons")


func _autosize_browsers() -> void:
	var logical_width := float(size.x) / EditorInterface.get_editor_scale()
	var compact := logical_width < 850
	_layout.get_node("%SectionPane").custom_minimum_size.x = _scaled(152 if compact else 168)
	_layout.get_node("%RecordPane").custom_minimum_size.x = _scaled(176 if compact else 212)
	_layout.get_node("%DetailInset").add_theme_constant_override("margin_left", _scaled(15 if compact else 18))
	_layout.get_node("%DetailInset").add_theme_constant_override("margin_right", _scaled(15 if compact else 18))


func _set_browsers_visible(shown: bool) -> void:
	for pane_name: String in ["SectionPane", "SectionRule", "RecordPane", "RecordRule"]:
		_layout.get_node("%" + pane_name).visible = shown and (not _single_record or not pane_name.begins_with("Record"))


func _input(event: InputEvent) -> void:
	if not visible or _quick_find.visible or _review.visible or _linked.visible:
		return
	if event is not InputEventKey or not event.pressed or event.echo:
		return
	if not (event.ctrl_pressed or event.meta_pressed) or event.alt_pressed or event.shift_pressed:
		return
	match event.keycode:
		KEY_K:
			_open_quick_find()
		KEY_F:
			_focus_filter()
		KEY_S:
			_save_active_source()
		KEY_B:
			_browser_toggle.button_pressed = not _browser_toggle.button_pressed
		_:
			return
	set_input_as_handled()


func _focus_filter() -> void:
	if _single_record:
		if _property_toolbar.visible:
			_property_filter.grab_focus()
			_property_filter.select_all()
		else:
			_open_quick_find()
		return
	_browser_toggle.button_pressed = true
	_search.grab_focus()
	_search.select_all()


func _settle_field(view: Window) -> void:
	var focused := view.gui_get_focus_owner()
	if focused is LineEdit or focused is TextEdit:
		focused.release_focus()


func _filter_properties(query: String) -> void:
	if is_instance_valid(_resource_form):
		_resource_form.set_filter(query)


func _set_property_sections(expanded: bool) -> void:
	if is_instance_valid(_resource_form):
		_resource_form.set_sections_expanded(expanded)


func _open_current_scene() -> void:
	var path := _active_path()
	if not path.is_empty():
		EditorInterface.open_scene_from_path(path)
		hide()


func _open_quick_find() -> void:
	var entries: Array[Dictionary] = [
		{"label": "Filter this section", "detail": "Ctrl+F", "group": "Actions", "action": _focus_filter},
	]
	if not _save_button.disabled:
		entries.append({"label": "Save changes", "detail": "Ctrl+S", "group": "Actions",
			"action": _save_active_source})
	if not _reload_button.disabled:
		entries.append({"label": "Reload active source", "group": "Actions", "action": _request_reload})
	if _scene_button.visible:
		entries.append({"label": "Open scene", "group": "Actions", "action": _open_current_scene})
	for section: TreeItem in _sections_by_id.values():
		var category: Dictionary = section.get_metadata(0)
		var category_title := Catalog.category_label(category)
		var category_context: String = category.group
		var keywords := "%s %s %s" % [category.name, category_context, category.get("description", "")]
		var nearby := Catalog.category_id(category) == Catalog.category_id(_category)
		entries.append({"label": category_title, "detail": category_context, "keywords": keywords,
			"group": "Sections", "nearby": nearby, "action": _select_category.bind(section)})
		var resource := _search_resource(category.get("path", "")) if not category.get("scene", false) else null
		for record: Dictionary in Catalog.describe_records(category, resource):
			var name := _display_record(category, record)
			var record_path: String = record.get("path", category.get("path", ""))
			var record_keywords := "%s %s %s" % [record.id, category_title, record_path]
			var active := nearby and _same_record(record, _record)
			var destination := _select_category.bind(section, record)
			if name != category_title or category.has("directory"):
				entries.append({"label": name, "detail": category_title, "keywords": record_keywords,
					"group": "Records", "nearby": active, "action": destination})
			_index_settings(entries, section, category, record, name, record_path, resource, record_keywords, active)
	var target_size := Vector2i(mini(_scaled(600), size.x - _scaled(40)), mini(_scaled(426), size.y - _scaled(48)))
	var context := _details_heading.text if not _record.is_empty() else "Workspace"
	_quick_find.open(context, entries, target_size, gui_get_focus_owner())


func _index_settings(entries: Array[Dictionary], section: TreeItem, category: Dictionary,
		record: Dictionary, name: String, path: String, resource: Resource, keywords: String, active: bool) -> void:
	if record.get("scene", false):
		if category.get("directory", "") != Catalog.WEAPON_SCENES:
			return
		var timing_keywords := "%s input buffer trace start trace end impact combo timing" % keywords
		entries.append({"label": "Attack timing", "detail": name, "keywords": timing_keywords,
			"group": "Settings", "nearby": active, "action": _open_setting.bind(section, record, "", 1)})
		if not Catalog.weapon_hit_shake_source(path).is_empty():
			entries.append({"label": "Hit feedback", "detail": name,
				"keywords": "%s hit shake rebound hard stop camera pitch yaw roll duration" % keywords,
				"group": "Settings", "nearby": active, "action": _open_setting.bind(section, record, "", 2)})
		return
	var properties: Array = category.get("fields", []).duplicate()
	var field: StringName = category.get("field", &"")
	var resource_form := field.is_empty() and not category.has("fields")
	var profile_labels := {}
	if resource_form:
		var object := resource if resource != null else _search_resource(path)
		if object != null:
			for spec: Dictionary in object.get_property_list():
				var label: String = spec.name
				if int(spec.type) != TYPE_NIL and (int(spec.usage) & PROPERTY_USAGE_EDITOR) != 0 and label != "script" and not label.begins_with("resource_"):
					properties.append(label)
		if object is AbilityDefinition:
			var gravefall := AbilitySchema.is_gravefall(object)
			var legacy_keys := AbilitySchema.keys(object.execution_profile, gravefall) if object.delivery == null \
				else PackedStringArray(object.execution_profile.keys())
			var managed: PackedStringArray = PackedStringArray() if object.delivery == null else object.delivery.profile_keys()
			for key: String in legacy_keys:
				if key in managed:
					continue
				var spec := AbilitySchema.field(key, gravefall)
				profile_labels[key] = spec[0] if not spec.is_empty() else PropertyHelp.property_label(key)
				properties.append(key)
			if object.delivery != null:
				_index_delivery_settings(entries, section, record, name, keywords, active, object.delivery)
	elif not field.is_empty() and resource != null:
		var collection: Variant = resource.get(field)
		var value: Variant = collection[record.key]
		if value is Dictionary:
			properties = value.keys()
	for property: Variant in properties:
		var key := String(property)
		var label := str(profile_labels.get(key, PropertyHelp.property_label(key))) if resource_form \
			else str(Fields.TITLES.get(key, PropertyHelp.property_label(key)))
		entries.append({"label": label, "detail": name, "keywords": "%s %s %s" % [keywords, name, key],
			"group": "Settings", "focused": active, "action": _open_setting.bind(section, record, key, -1)})


func _index_delivery_settings(entries: Array[Dictionary], section: TreeItem, record: Dictionary,
		name: String, keywords: String, active: bool, delivery: AbilityDelivery) -> void:
	for property: Dictionary in delivery.get_property_list():
		if int(property.type) == TYPE_NIL or (int(property.usage) & PROPERTY_USAGE_EDITOR) == 0 \
				or (int(property.usage) & PROPERTY_USAGE_SCRIPT_VARIABLE) == 0:
			continue
		var key := str(property.name)
		var label := PropertyHelp.property_label(key)
		var action := _open_setting.bind(section, record, key, -1) if delivery.is_built_in() \
			else _open_linked_setting.bind(section, record, delivery.resource_path, key)
		entries.append({"label": label, "detail": name, "keywords": "%s %s %s" % [keywords, name, key],
			"group": "Settings", "focused": active, "action": action})


func _open_linked_setting(section: TreeItem, record: Dictionary, path: String, property: String) -> void:
	_select_category(section, record)
	if _open_linked_record(path):
		var filter: LineEdit = _linked.get_node("%ReferenceFilter")
		filter.text = property
		_filter_linked_properties(property)
		filter.grab_focus()


func _search_resource(path: String) -> Resource:
	if _modified.has(path):
		return _drafts.get(path)
	return ResourceLoader.load(path) as Resource if not path.is_empty() and ResourceLoader.exists(path) else null


func _open_setting(section: TreeItem, record: Dictionary, property: String, tab: int) -> void:
	if tab >= 0:
		_last_tabs[record.path] = tab
	_select_category(section, record)
	if property.is_empty():
		return
	if _property_toolbar.visible:
		_property_filter.text = property
		_filter_properties(property)
		_property_filter.grab_focus()
	else:
		_reveal_field.call_deferred(property)


func _reveal_field(property: String) -> void:
	var label := PropertyHelp.property_label(property)
	for child: Node in _field_panel.find_children("*", "Label", true, false):
		if child.get_meta(&"workbench_property", "") == property or child.text == label:
			_fields_scroll.ensure_control_visible(child)
			return


func _build_categories() -> void:
	var root := _categories.create_item()
	var first: TreeItem
	for group: Dictionary in Catalog.GROUPS:
		var parent := _categories.create_item(root)
		for index: int in group.categories.size():
			var category: Dictionary = group.categories[index]
			var item := parent if index == 0 else _categories.create_item(parent)
			var route := category.duplicate()
			route["group"] = group.name
			item.set_text(0, group.name if index == 0 else route.get("nav_label", Catalog.category_label(route)))
			item.set_tooltip_text(0, route.get("description", route.name))
			item.set_metadata(0, route)
			_sections_by_id[Catalog.category_id(route)] = item
			if first == null:
				first = item
		parent.collapsed = true
	if first != null:
		_select_category(first)
		_categories.scroll_to_item(first)


func _on_category_selected() -> void:
	if _section_rebuild:
		return
	var selected := _categories.get_selected()
	if selected == null or selected.get_metadata(0) == null:
		return
	_show_category(selected.get_metadata(0))


func _select_category(item: TreeItem, preferred: Dictionary = {}) -> void:
	_section_rebuild = true
	item.get_parent().collapsed = false
	item.select(0)
	_categories.ensure_cursor_is_visible()
	_section_rebuild = false
	_show_category(item.get_metadata(0), preferred)


func _show_category(category: Dictionary, preferred: Dictionary = {}) -> void:
	if category != _category or not preferred.is_empty():
		_search.text = ""
	_category = category
	_record = preferred
	_record_heading.text = Catalog.category_label(_category)
	_record_heading.tooltip_text = _category.get("description", "")
	_refresh_records()


func browse_reference(category: String, path: String, record: Dictionary = {}) -> bool:
	for item: TreeItem in _sections_by_id.values():
		var route: Dictionary = item.get_metadata(0)
		if not Catalog.matches_category(route, category):
			continue
		_select_category(item, record if not record.is_empty() else {"path": path})
		return _active_path() == path
	return false


func open_effect_reference(path: String) -> bool:
	return open_source_reference("Effects", path)


func open_source_reference(category: String, path: String) -> bool:
	return _open_linked_record(path, "", category)


func _build_linked_editor() -> void:
	_linked = ReferenceEditor.instantiate()
	_linked.theme = theme
	_linked.min_size = Vector2i(_scaled(440), _scaled(360))
	add_child(_linked)
	_linked.close_requested.connect(_close_linked_editor)
	_linked.window_input.connect(_linked_input)
	_linked.get_node("%ReferenceBack").pressed.connect(_back_linked_record)
	_linked.get_node("%ReferenceReload").pressed.connect(_request_linked_reload)
	_linked.get_node("%ReferenceSave").pressed.connect(_save_linked_source)
	_linked.get_node("%ReferenceFilter").text_changed.connect(_filter_linked_properties)
	_linked_review = ConfirmationDialog.new()
	_linked_review.title = "Reload linked record"
	_linked_review.ok_button_text = "Discard draft and reload"
	_linked_review.confirmed.connect(_reload_linked_source)
	_linked.add_child(_linked_review)


func _build_resource_form(parent: Control, resource: Resource, path: String) -> ResourceForm:
	var form := ResourceForm.new()
	form.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(form)
	form.build(resource, _form_changed.bind(path, resource.get_instance_id()), _open_linked_record)
	return form


func _form_changed(path: String, draft_id: int) -> void:
	var draft := _drafts.get(path) as Resource
	if draft != null and draft.get_instance_id() == draft_id:
		_watch_draft_value(draft, path, draft_id)
		_mark_modified(path)


func _open_enemy_ability(path: String, display_name: String) -> void:
	_open_linked_record(path, display_name, "Enemies  /  " + _details_heading.text)


func _resource_title(resource: Resource, path: String) -> String:
	var caption := resource.resource_name
	var display_name: Variant = resource.get("display_name")
	if display_name is String and not display_name.is_empty():
		caption = display_name
	return caption if not caption.is_empty() else path.get_file().get_basename().capitalize()


func _open_linked_record(path: String, display_name := "", context := "") -> bool:
	var draft := _load_source(path)
	if draft is PackedScene or draft is AudioStream or draft is Texture2D:
		if not Engine.is_editor_hint():
			return false
		var native_editor := _linked if _linked.visible else self
		_settle_field(native_editor)
		_resume_linked_editor = _linked.visible
		_linked.hide()
		hide()
		if draft is PackedScene:
			EditorInterface.open_scene_from_path.call_deferred(path)
		else:
			EditorInterface.inspect_object.call_deferred(ResourceLoader.load(path))
		return true
	if draft == null or draft is Script:
		var error := "Could not open the linked resource."
		if _linked.visible:
			_set_linked_status(error, Style.ERROR)
		else:
			_set_status(error, Style.ERROR)
		return false
	var already_open := _linked.visible
	if already_open:
		_settle_field(_linked)
		if path == _linked_path:
			return true
		_linked_history.append(_linked_path)
	else:
		_settle_field(self)
		_linked_history.clear()
		_linked_context = context if not context.is_empty() else _details_heading.text
	_present_linked_record(path, draft, display_name)
	if not already_open:
		_linked.popup_centered_clamped(Vector2i(_scaled(740), _scaled(710)), 0.88)
	return true


func _restore_linked_editor() -> void:
	if visible and _resume_linked_editor and is_instance_valid(_linked):
		_resume_linked_editor = false
		_linked.show()
		_linked.grab_focus()


func _present_linked_record(path: String, resource: Resource, display_name := "") -> void:
	var same_record := _linked_path == path
	_linked_path = path
	var heading := display_name if not display_name.is_empty() else _resource_title(resource, path)
	_linked.title = heading + " · RPG Workbench"
	_linked.get_node("%ReferenceTitle").text = heading
	_linked.get_node("%ReferenceContext").text = _linked_context
	var source: Label = _linked.get_node("%ReferenceSource")
	source.text = path.trim_prefix("res://")
	source.tooltip_text = path
	var usage: Label = _linked.get_node("%ReferenceUsage")
	var names := PackedStringArray()
	if resource is AbilityDefinition:
		for owner: Dictionary in _ability_owners(path):
			names.append(owner.name)
	elif resource is AbilityDelivery or resource is AbilityPresentation or resource is AbilityProjectile \
			or resource is RPGSoundCue or resource is EffectDefinition:
		names = Catalog.ability_users(path)
	usage.visible = not names.is_empty()
	usage.text = ("Shared by " if names.size() > 1 else "Used by ") + ", ".join(names)
	usage.tooltip_text = usage.text
	_linked.get_node("%ReferenceBack").visible = not _linked_history.is_empty()
	var content: VBoxContainer = _linked.get_node("%ReferenceForm")
	for child in content.get_children():
		content.remove_child(child)
		child.queue_free()
	var filter: LineEdit = _linked.get_node("%ReferenceFilter")
	if not same_record:
		filter.text = ""
	_linked_form = _build_resource_form(content, resource, path)
	_linked_form.set_filter(filter.text)
	if not same_record:
		_linked.get_node("%ReferenceScroll").scroll_vertical = 0
	_refresh_linked_status()


func _back_linked_record() -> void:
	if _linked_history.is_empty():
		return
	_settle_field(_linked)
	var index := _linked_history.size() - 1
	var path := _linked_history[index]
	var draft := _load_source(path)
	if draft == null:
		_set_linked_status("Could not reopen the previous linked record.", Style.ERROR)
		return
	_linked_history.remove_at(index)
	_present_linked_record(path, draft)


func _close_linked_editor() -> void:
	_settle_field(_linked)
	_linked.hide()
	_linked_path = ""
	_linked_history.clear()


func _linked_input(event: InputEvent) -> void:
	if _linked_review.visible or event is not InputEventKey or not event.pressed or event.echo:
		return
	if event.keycode == KEY_ESCAPE:
		_close_linked_editor()
	elif event.keycode == KEY_S and (event.ctrl_pressed or event.meta_pressed):
		_save_linked_source()
	elif event.keycode == KEY_F and (event.ctrl_pressed or event.meta_pressed):
		var filter: LineEdit = _linked.get_node("%ReferenceFilter")
		filter.grab_focus()
		filter.select_all()
	else:
		return
	_linked.set_input_as_handled()


func _filter_linked_properties(query: String) -> void:
	if is_instance_valid(_linked_form):
		_linked_form.set_filter(query)


func _ability_owners(path: String) -> Array[Dictionary]:
	var enemy_route := _sections_by_id.get(Catalog.ENEMY_SCENES) as TreeItem
	if enemy_route == null:
		return []
	return EnemyLinks.owners_for(path, Catalog.describe_records(enemy_route.get_metadata(0), null))


func _add_ability_owners(path: String) -> void:
	var owners := _ability_owners(path)
	if owners.is_empty():
		return
	var caption := _heading("Used by", 13)
	caption.tooltip_text = "Enemy records whose ability loadouts reference this exact source."
	_field_panel.add_child(caption)
	var links := HFlowContainer.new()
	_field_panel.add_child(links)
	for owner: Dictionary in owners:
		var button := Button.new()
		button.text = str(owner.name)
		button.theme_type_variation = &"WorkbenchQuiet"
		button.tooltip_text = "Open %s and inspect its ability loadout." % owner.name
		button.pressed.connect(browse_reference.bind("Enemy scenes and stats", str(owner.path)))
		links.add_child(button)


func _refresh_records(refresh_index := true) -> void:
	var previous: Dictionary = _record
	if refresh_index:
		var resource := _load_source(_category.get("path", "")) if not _category.get("scene", false) else null
		_record_index = Catalog.describe_records(_category, resource)
	var search := _search.text.strip_edges().to_lower()
	_record_rebuild = true
	_records.clear()
	var root := _records.create_item()
	var first: TreeItem
	var keep: TreeItem
	var count := 0
	var entries := _record_index
	_single_record = entries.size() == 1 and not _category.has("field") and not _category.has("directory")
	_set_browsers_visible(_browser_toggle.button_pressed)
	for entry: Dictionary in entries:
		var label := _display_record(_category, entry)
		var searchable := ("%s %s" % [label, entry.id]).to_lower().replace("_", " ")
		if not _contains_terms(searchable, search):
			continue
		var item := _records.create_item(root)
		item.set_text(0, label)
		item.set_tooltip_text(0, label if entry.id.is_empty() else "%s · %s" % [label, entry.id])
		item.set_metadata(0, entry)
		if first == null:
			first = item
		if not previous.is_empty() and _same_record(entry, previous):
			keep = item
		count += 1
	_record_count.text = "%d %s" % [count, "record" if count == 1 else "records"]
	if count != entries.size():
		_record_count.text = "%d of %d records" % [count, entries.size()]
	var selected := keep if keep != null else first
	if selected != null:
		selected.select(0)
		_records.ensure_cursor_is_visible()
	_record_rebuild = false
	if refresh_index or keep == null:
		_show_record(selected.get_metadata(0) if selected != null else {})


func _same_record(entry: Dictionary, previous: Dictionary) -> bool:
	if entry.has("key") or previous.has("key"):
		return entry.get("key") == previous.get("key")
	if entry.has("path") or previous.has("path"):
		return entry.get("path", _category.get("path", "")) == previous.get("path", "")
	return entry.get("id") == previous.get("id") and entry.get("name") == previous.get("name")


func _display_record(category: Dictionary, record: Dictionary) -> String:
	if record.name == category.name:
		return Catalog.category_label(category)
	if category.get("directory") == Catalog.WEAPON_SCENES and str(record.id).ends_with("_2h"):
		return str(record.id).trim_suffix("_2h").capitalize() + " 2H"
	return record.name


func _contains_terms(searchable: String, search: String) -> bool:
	for term: String in search.replace("_", " ").split(" ", false):
		if term not in searchable:
			return false
	return true


func _on_record_selected() -> void:
	if _record_rebuild:
		return
	var selected := _records.get_selected()
	_show_record(selected.get_metadata(0) if selected != null else {})


func _edit_selected_record() -> void:
	if not _record.get("scene", false) and not _category.has("field") and not _category.has("fields"):
		_open_linked_record(_active_path())


func _show_record(record: Dictionary) -> void:
	_record = record
	_resource_form = null
	_inventory_appearance.hide()
	_inventory_appearance.bind_style(null)
	for child in _field_panel.get_children():
		_field_panel.remove_child(child)
		child.queue_free()
	_fields_scroll.scroll_vertical = 0
	var path := _active_path() if not _record.is_empty() else ""
	var is_scene := bool(_record.get("scene", false))
	var resource := null if is_scene else _load_source(path)
	var shake_path := Catalog.weapon_hit_shake_source(path) if is_scene else ""
	var shake_draft := _load_source(shake_path)
	var heading := _display_record(_category, _record) if not _record.is_empty() else "No matching records"
	_details_heading.text = heading
	var group_name: String = _category.get("group", "Workspace")
	var category_name := Catalog.category_label(_category)
	_breadcrumb.text = group_name if group_name == category_name else "%s  /  %s" % [group_name, category_name]
	_breadcrumb.tooltip_text = _breadcrumb.text
	_source_label.text = _category.get("description", "")
	_source_label.tooltip_text = _source_label.text + ("\n" + path if not path.is_empty() else "")
	if shake_draft != null:
		_source_label.tooltip_text += "\nHit feedback edits · " + shake_path
	_scene_button.visible = is_scene
	_scene_button.tooltip_text = "Open %s in the Godot scene editor." % path
	_tabs.hide()
	for tab: Node in _tabs.get_children():
		_tabs.remove_child(tab)
		tab.queue_free()
	_property_filter.text = ""
	_property_toolbar.hide()
	_fields_scroll.show()
	_refresh_status()
	if is_scene:
		_build_scene_tabs(path, shake_path, shake_draft)
		return
	if _record.is_empty() or resource == null:
		if not path.is_empty() and resource == null:
			_set_status("The source could not be loaded.", Style.ERROR)
		elif _category.has("name"):
			_field_panel.add_child(_heading("Change the record filter or use Quick find.", 14))
		return
	var field: StringName = _category.get("field", &"")
	if _category.has("fields"):
		_build_subset(resource, path)
	elif field.is_empty():
		_property_toolbar.show()
		if resource is AbilityDefinition:
			_add_ability_owners(path)
		_resource_form = _build_resource_form(_field_panel, resource, path)
		if path == Catalog.INVENTORY_ITEM_STYLE:
			_inventory_appearance.bind_style(resource)
			_inventory_appearance.show()
	else:
		_build_record(resource, path, field, _record.key)


func _build_scene_tabs(path: String, shake_path: String, shake_draft: Resource) -> void:
	if path == Catalog.PLAYER_SCENE:
		_field_panel.add_child(_heading("Movement and charge are authored on the Player node.", 14))
		return
	var scene := ResourceLoader.load(path, "PackedScene") as PackedScene
	if scene == null:
		return
	var is_enemy := path.begins_with(Catalog.ENEMY_SCENES + "/")
	var names := PackedStringArray(["Abilities", "Model"]) if is_enemy else PackedStringArray(["Model"])
	if path.begins_with(Catalog.WEAPON_SCENES + "/"):
		names.append("Attack timing")
		if shake_draft != null:
			names.append("Hit feedback")
	elif ResourceLoader.exists(path.get_basename() + "_motion.tres"):
		names.append("Animation")
	if names.size() > 1:
		_tabs.show()
		var group := ButtonGroup.new()
		for index: int in names.size():
			var tab := Button.new()
			tab.text = names[index]
			tab.toggle_mode = true
			tab.button_group = group
			tab.button_pressed = index == _last_tabs.get(path, 0)
			tab.theme_type_variation = &"WorkbenchTab"
			tab.pressed.connect(_select_scene_tab.bind(path, index))
			_tabs.add_child(tab)
	match names[mini(_last_tabs.get(path, 0), names.size() - 1)]:
		"Abilities":
			var ability_table := EnemyRecord.instantiate()
			ability_table.configure(scene, _open_enemy_ability)
			_field_panel.add_child(ability_table)
		"Hit feedback":
			var shake := WeaponHitShake.new()
			shake.name = &"WeaponHitShake"
			shake.configure(scene, path.get_file().get_basename(), shake_draft,
				_mark_modified.bind(shake_path), _hit_shake_state)
			_field_panel.add_child(shake)
		"Attack timing":
			var viewer := Preview.new()
			viewer.offer_scene(scene, "Preview model", false)
			var timing := WeaponTiming.new()
			timing.configure(scene, viewer, func() -> void: _open_animation_player(path))
			_field_panel.add_child(timing)
			_field_panel.add_child(viewer)
		"Animation":
			var open_animation := Button.new()
			open_animation.text = "Open AnimationPlayer"
			open_animation.tooltip_text = "Edit this enemy's clips. Set gameplay windup and recovery on the linked ability records."
			open_animation.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
			open_animation.pressed.connect(_open_animation_player.bind(path))
			_field_panel.add_child(open_animation)
		_:
			var viewer := Preview.new()
			viewer.offer_scene(scene, "Model preview", false, true)
			_field_panel.add_child(viewer)


func _select_scene_tab(path: String, index: int) -> void:
	if _last_tabs.get(path, 0) != index:
		_last_tabs[path] = index
		_show_record(_record)
		if index < _tabs.get_child_count():
			_tabs.get_child(index).grab_focus()


func _build_subset(resource: Resource, path: String) -> void:
	var values := {}
	for field: StringName in _category.fields:
		var value: Variant = resource.get(field)
		if value != null:
			values[String(field)] = value
	var write := func(next: Dictionary) -> void:
		for key: String in next:
			resource.set(key, next[key])
		_mark_modified(path)
	_add_fields(values, write, &"", "")


func _build_record(resource: Resource, path: String, field: StringName, key: Variant) -> void:
	if _category.get("tier", false):
		var values := {"level": resource.tier_levels[key], "multiplier": resource.tier_multipliers[key]}
		var write_tier := func(next: Dictionary) -> void:
			resource.tier_levels[key] = int(next.level)
			resource.tier_multipliers[key] = float(next.multiplier)
			_mark_modified(path)
		_add_fields(values, write_tier, field, "")
		return
	var collection: Variant = resource.get(field)
	var write := func(next: Variant) -> void:
		collection[key] = next
		_watch_draft_value(next, path, resource.get_instance_id())
		_mark_modified(path)
	var record: Variant = collection[key]
	if field == &"legendaries":
		record = record.duplicate(true)
		record["drop_weight"] = float(record.get("drop_weight", 1.0))
		record["effect"] = str(record.get("effect", ""))
		record["affix_tier"] = int(record.get("affix_tier", 4))
		record["stat_ranges"] = record.get("stat_ranges", {})
	_add_fields(record, write, field, str(_record.name))


func _add_fields(values: Variant, write: Callable, kind: StringName, key: String) -> void:
	if values is Dictionary and kind in [&"bases", &"types", &"legendaries"]:
		var family := str(values.get("type", _record.get("key", "") if kind == &"types" else ""))
		var base_id := str(values.get("id", "")) if kind == &"bases" else ""
		if kind == &"legendaries":
			base_id = str(values.get("base_id", ""))
			var gear_catalogue := _load_source(Catalog.GEAR)
			for base: Dictionary in gear_catalogue.bases:
				if base.id == base_id:
					family = base.type
					break
		var thumbnail := ItemArt.texture_for_base(base_id, family)
		var model := HeldModels.scene_for(base_id, family)
		if thumbnail != null or model != null:
			var viewer := Preview.new()
			viewer.add_icon(thumbnail, "Inventory icon")
			if model != null:
				viewer.offer_scene(model, "View base model", false)
			_field_panel.add_child(viewer)
	if kind == &"cards":
		var viewer := Preview.new()
		viewer.add_icon(CardFace.art_texture(int(values.art)), "Card illustration")
		_field_panel.add_child(viewer)
	var form := Fields.new()
	form.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var route_fields: Array = _category.get("fields", [])
	if not (&"life_by_level" in route_fields or &"power_by_level" in route_fields):
		form.custom_maximum_size.x = _scaled(420 if _single_record else 560)
	_field_panel.add_child(form)
	var gear := _load_source(Catalog.GEAR)
	var types := PackedStringArray()
	var bases := PackedStringArray()
	if gear != null:
		types = PackedStringArray(gear.types.keys())
		for base: Dictionary in gear.bases:
			bases.append(base.id)
	var choices := {}
	if kind == &"legendaries":
		choices[""] = "No special effect"
		var definitions := _load_source(Catalog.LEGENDARIES)
		for definition: Dictionary in definitions.legendaries:
			var effect := str(definition.get("effect", ""))
			if not effect.is_empty():
				choices[effect] = effect.capitalize()
	elif kind == &"recipes":
		var definitions := _load_source(Catalog.AFFIXES)
		for pool: Array in [definitions.prefixes, definitions.suffixes]:
			for definition: Dictionary in pool:
				choices[definition.id] = definition.name
	form.build(values, write, kind, key, types, bases, choices)


func _active_path() -> String:
	return _record.get("path", _category.get("path", "")) if not _record.is_empty() else ""


func _active_save_path() -> String:
	var path := _active_path()
	return Catalog.weapon_hit_shake_source(path) if _record.get("scene", false) else path


func _open_animation_player(path: String) -> void:
	EditorInterface.open_scene_from_path(path)
	hide()
	await get_tree().process_frame
	var scene := EditorInterface.get_edited_scene_root()
	if scene == null or scene.scene_file_path != path:
		return
	var animation_player := scene.find_child("AnimationPlayer", true, false)
	if animation_player != null:
		EditorInterface.get_selection().clear()
		EditorInterface.get_selection().add_node(animation_player)
		EditorInterface.edit_node(animation_player)


func _load_source(path: String) -> Resource:
	if path.is_empty() or not ResourceLoader.exists(path):
		return null
	if _modified.has(path):
		return _drafts.get(path)
	var disk_hash := FileAccess.get_sha256(path)
	if _hashes.get(path, "") == disk_hash and _drafts.has(path):
		return _drafts[path]
	var draft := ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE)
	if draft == null:
		return null
	_drafts[path] = draft
	_hashes[path] = disk_hash
	_watch_draft_value(draft, path, draft.get_instance_id())
	return draft


func _watch_draft_value(value: Variant, path: String, draft_id: int, visited: Dictionary[int, bool] = {}) -> void:
	if value is Resource:
		var resource := value as Resource
		var source_file := resource.resource_path.get_slice("::", 0)
		var object_id := resource.get_instance_id()
		if (not source_file.is_empty() and source_file != path) or visited.has(object_id) or resource is Script:
			return
		visited[object_id] = true
		var on_change := _draft_resource_changed.bind(path, draft_id)
		if not resource.changed.is_connected(on_change):
			resource.changed.connect(on_change)
		for property: Dictionary in resource.get_property_list():
			if (int(property.usage) & PROPERTY_USAGE_STORAGE) != 0 and property.type in [TYPE_OBJECT, TYPE_ARRAY, TYPE_DICTIONARY]:
				_watch_draft_value(resource.get(property.name), path, draft_id, visited)
	elif value is Array:
		for entry: Variant in value:
			_watch_draft_value(entry, path, draft_id, visited)
	elif value is Dictionary:
		for entry: Variant in value.values():
			_watch_draft_value(entry, path, draft_id, visited)


func _draft_resource_changed(path: String, draft_id: int) -> void:
	var draft := _drafts.get(path) as Resource
	if draft != null and draft.get_instance_id() == draft_id:
		_mark_modified(path)


func _mark_modified(path: String) -> void:
	if path.is_empty():
		return
	_modified[path] = true
	_refresh_status()
	if path == _linked_path:
		_refresh_linked_status()


func _refresh_status() -> void:
	var path := _active_save_path()
	var editable := not path.is_empty()
	var enemy_record := _active_path().begins_with(Catalog.ENEMY_SCENES + "/")
	_reload_button.disabled = not editable
	_save_button.disabled = not editable or not _modified.has(path)
	var name := path.get_file()
	_save_button.tooltip_text = "Save all draft edits to %s. Ctrl+S" % name if editable else "Save scene edits in Godot."
	if enemy_record:
		_save_button.tooltip_text = "Open an ability to save edits to its linked record."
	_reload_button.tooltip_text = "Reload %s from disk." % name if editable else "Reload scene edits from the Godot editor."
	var count := _modified.size()
	if _modified.has(path):
		_set_status("Unsaved changes · " + name, Style.AMBER)
	elif editable:
		_set_status("Source · " + name, Style.MUTED)
	elif enemy_record:
		_set_status("Ability edits save to their linked records", Style.MUTED)
	elif _record.get("scene", false):
		_set_status("Scene edits are saved in Godot", Style.MUTED)
	else:
		_set_status("Quick find  Ctrl+K", Style.MUTED)
	_draft_status.text = "%d unsaved %s" % [count, "source" if count == 1 else "sources"] if count else "All drafts saved"
	_draft_status.add_theme_color_override("font_color", Style.AMBER if count else Style.MUTED)
	_draft_status.add_theme_font_size_override("font_size", _scaled(12))
	var sources := PackedStringArray()
	for draft: String in _modified:
		sources.append(draft)
	_draft_status.tooltip_text = "\n".join(sources)
	if not path.is_empty():
		_status.tooltip_text += "\n" + path


func _set_status(message: String, color: Color) -> void:
	_status.text = message
	_status.tooltip_text = message
	_status.add_theme_color_override("font_color", color)


func _save_active_source() -> void:
	_settle_field(self)
	var path := _active_save_path()
	if not _modified.has(path):
		return
	var error := _write_source(path)
	if not error.is_empty():
		_set_status(error, Style.ERROR)
		return
	_refresh_records()
	_set_status("Saved " + path.trim_prefix("res://"), Style.ACCENT)


func _write_source(path: String) -> String:
	var resource: Resource = _drafts.get(path)
	if resource == null or not _modified.has(path):
		return "There are no draft changes to save."
	if FileAccess.get_sha256(path) != _hashes[path]:
		return "Source changed on disk. Draft retained. Review it before reloading."
	var error := Validation.check(path, resource, _load_source(Catalog.GEAR))
	if not error.is_empty():
		return error
	var result := ResourceSaver.save(resource, path)
	if result != OK:
		return "Could not save the source. %s" % error_string(result)
	# Refresh the actual resource used by preloads, open inspectors and preview consumers.
	ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_REPLACE)
	# Rebuild the Workbench from the serialized data. Dirty drafts remain separate from it.
	_drafts.erase(path)
	_hashes.erase(path)
	_modified.erase(path)
	var filesystem := EditorInterface.get_resource_filesystem()
	if filesystem != null and not filesystem.is_scanning():
		filesystem.update_file(path)
	return ""


func _request_reload() -> void:
	_settle_field(self)
	var path := _active_save_path()
	if path.is_empty():
		return
	if _modified.has(path):
		_review.dialog_text = "Discard your unsaved changes to %s and reload it from disk?" % path.get_file()
		_review.popup_centered()
	else:
		_reload_active_source()


func _reload_active_source() -> void:
	var path := _active_save_path()
	if not _read_source_again(path):
		_set_status("Could not reload the source.", Style.ERROR)
		return
	_refresh_records()
	_set_status("Reloaded " + path.trim_prefix("res://"), Style.ACCENT)


func _read_source_again(path: String) -> bool:
	if path.is_empty() or ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_REPLACE) == null:
		return false
	_drafts.erase(path)
	_modified.erase(path)
	_hashes.erase(path)
	return true


func _refresh_linked_status() -> void:
	var name := _linked_path.get_file()
	var dirty := _modified.has(_linked_path)
	var save: Button = _linked.get_node("%ReferenceSave")
	save.disabled = not dirty
	save.tooltip_text = "Save every draft edit to %s. Ctrl+S" % name
	_linked.get_node("%ReferenceReload").tooltip_text = "Reload %s from disk." % name
	_set_linked_status(("Unsaved changes · " if dirty else "Source · ") + name,
		Style.AMBER if dirty else Style.MUTED)


func _set_linked_status(message: String, color: Color) -> void:
	var label: Label = _linked.get_node("%ReferenceStatus")
	label.text = message
	label.tooltip_text = message
	label.add_theme_color_override("font_color", color)


func _save_linked_source() -> void:
	_settle_field(_linked)
	var path := _linked_path
	if not _modified.has(path):
		return
	var error := _write_source(path)
	if not error.is_empty():
		_set_linked_status(error, Style.ERROR)
		return
	_refresh_linked_source()
	_set_linked_status("Saved " + path.get_file(), Style.ACCENT)


func _request_linked_reload() -> void:
	_settle_field(_linked)
	if _modified.has(_linked_path):
		_linked_review.dialog_text = "Discard your unsaved changes to %s and reload it?" % _linked_path.get_file()
		_linked_review.popup_centered()
	else:
		_reload_linked_source()


func _reload_linked_source() -> void:
	var path := _linked_path
	if not _read_source_again(path):
		_set_linked_status("Could not reload the source.", Style.ERROR)
		return
	_refresh_linked_source()
	_set_linked_status("Reloaded " + path.get_file(), Style.ACCENT)


func _refresh_linked_source() -> void:
	var path := _linked_path
	_refresh_records()
	var draft := _load_source(path)
	if draft != null:
		_present_linked_record(path, draft)


func _heading(message: String, font_size := 14) -> Label:
	var heading := Label.new()
	heading.text = message
	heading.add_theme_font_size_override("font_size", _scaled(font_size))
	return heading


func _scaled(value: int) -> int:
	return roundi(EditorInterface.get_editor_scale() * value)

