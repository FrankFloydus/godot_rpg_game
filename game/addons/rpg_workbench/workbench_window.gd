@tool
extends Window
## Browse runtime records, edit a draft, and save it back to its owning resource.

const Layout := preload("res://addons/rpg_workbench/workbench_layout.tscn")
const QuickFind := preload("res://addons/rpg_workbench/workbench_quick_find.tscn")
const Style := preload("res://addons/rpg_workbench/workbench_style.gd")
const PropertyHelp := preload("res://addons/rpg_workbench/workbench_property_help.gd")
const ResourceForm := preload("res://addons/rpg_workbench/workbench_resource_form.gd")
const ReferenceEditor := preload("res://addons/rpg_workbench/workbench_reference_editor.tscn")
const RagdollEditor := preload("res://addons/rpg_workbench/workbench_ragdoll_editor.tscn")
const RagdollForm := preload("res://addons/rpg_workbench/workbench_ragdoll_editor.gd")
const EnemyRecord := preload("res://addons/rpg_workbench/workbench_enemy_record.tscn")
const EnemyLinks := preload("res://addons/rpg_workbench/workbench_enemy_record.gd")
const EnemyLoadout := preload("res://addons/rpg_workbench/workbench_enemy_links.gd")
const EnemyBoneDamage := preload("res://addons/rpg_workbench/workbench_bone_damage.tscn")
const BoneDamageProfile := preload("res://data/combat/enemy_bone_damage_profile.gd")
const AbilitySchema := preload("res://addons/rpg_workbench/workbench_ability_schema.gd")
const ENEMY_TABS := ["Abilities", "Model", "Ragdoll", "Bone Damage"]

const Catalog := preload("res://addons/rpg_workbench/workbench_catalog.gd")
const Fields := preload("res://addons/rpg_workbench/workbench_fields.gd")
const Validation := preload("res://addons/rpg_workbench/workbench_validation.gd")
const Preview := preload("res://addons/rpg_workbench/workbench_preview.gd")
const WeaponTiming := preload("res://addons/rpg_workbench/workbench_weapon_timing.gd")
const WeaponHitShake := preload("res://addons/rpg_workbench/workbench_hit_shake.gd")
const WeaponImpact := preload("res://addons/rpg_workbench/workbench_weapon_impact.tscn")
const WeaponBaseItems := preload("res://addons/rpg_workbench/workbench_weapon_base_items.tscn")
const ItemArt := preload("res://shared/ui/items/item_art.gd")
const HeldModels := preload("res://script/items/held_item_models.gd")
const CardFace := preload("res://shared/ui/cards/card_face.gd")
const InventoryAppearance := preload("res://shared/ui/inventory/inventory_appearance_preview.gd")

class LinkedPage:
	var path: String
	var display_name: String
	var effect_prefix: String

	func _init(source: String, caption := "", prefix := "") -> void:
		path = source
		display_name = caption
		effect_prefix = prefix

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
var _tabs: HFlowContainer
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
var _linked_ragdoll: RagdollForm
var _inventory_appearance: InventoryAppearance
var _fields_scroll: ScrollContainer
var _field_panel: VBoxContainer
var _simulators: VBoxContainer
var _simulator_views: Dictionary[String, Control] = {}
var _category: Dictionary = {}
var _record: Dictionary = {}
var _linked: Window
var _linked_page := LinkedPage.new("")
var _linked_path: String:
	get:
		return _linked_page.path
var _linked_context := ""
var _linked_history: Array[LinkedPage] = []
var _linked_review: ConfirmationDialog
var _resume_linked_editor := false
var _drafts: Dictionary[String, Resource] = {}
var _hashes: Dictionary[String, String] = {}
var _modified: Dictionary[String, bool] = {}
var _hit_shake_state: Dictionary = {}
var _weapon_impact_state: Dictionary[String, int] = {}
var _weapon_base_by_family: Dictionary[String, String] = {}
var _enemy_damage_bones: Dictionary[String, StringName] = {}
var _new_record_dialog: ConfirmationDialog
var _new_record_kind := ""
var _new_record_directory := ""
var _new_record_callback := Callable()
var _created_record_callbacks: Dictionary[String, Callable] = {}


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
	_simulators = _layout.get_node("%Simulators")
	_save_button = _layout.get_node("%SaveButton")
	_reload_button = _layout.get_node("%ReloadButton")
	_browser_toggle = _layout.get_node("%BrowserToggle")
	_layout.get_node("%NewRecord").pressed.connect(_open_new_record)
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
	_new_record_dialog = preload("res://addons/rpg_workbench/workbench_new_record.tscn").instantiate()
	_new_record_dialog.theme = theme
	add_child(_new_record_dialog)
	var new_name: LineEdit = _new_record_dialog.get_node("%RecordName")
	var new_id: LineEdit = _new_record_dialog.get_node("%RecordId")
	new_name.text_changed.connect(func(value: String) -> void:
		new_id.placeholder_text = _record_slug(value))
	_new_record_dialog.confirmed.connect(_confirm_new_record)
	_new_record_dialog.register_text_enter(new_name)
	_new_record_dialog.register_text_enter(new_id)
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
			var record_keywords := "%s %s %s %s" % [record.id, category_title, record_path, record.get("help", "")]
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
		var tabs := Catalog.weapon_tabs(path)
		var terms := {
			"Combat": "ability damage stamina tempo melee reach sweep cleave",
			"Attack timing": "input buffer trace start trace end impact combo timing",
			"Hit feedback": "hit shake rebound hard stop camera pitch yaw roll duration",
			"Hit stop": "global game freeze hit kill light charged duration pause",
			"Lethal impact": "overkill severance launch speed impulse corpse death ragdoll",
			"Motion": "sway gait bob breath jump landing first person",
			"Base items": "type stats damage implicits affixes equipment",
		}
		for index: int in tabs.size():
			var tab := tabs[index]
			entries.append({"label": tab, "detail": name, "keywords": "%s %s" % [keywords, terms.get(tab, "")],
				"group": "Settings", "nearby": active, "action": _open_setting.bind(section, record, "", index)})
		return
	var properties: Array = category.get("fields", []).duplicate()
	var field: StringName = category.get("field", &"")
	var effect_prefix: String = record.get("effect_prefix", "")
	var exclusions: Array = category.get("exclude_fields", [])
	var resource_form := not effect_prefix.is_empty() or bool(category.get("typed_fields", false)) \
		or (field.is_empty() and not category.has("fields"))
	var profile_labels := {}
	if not effect_prefix.is_empty():
		properties = Catalog.legendary_effect_fields(_search_resource(path), effect_prefix)
	elif resource_form and not category.has("fields"):
		var object := resource if resource != null else _search_resource(path)
		if object != null:
			for spec: Dictionary in object.get_property_list():
				var label: String = spec.name
				if int(spec.type) != TYPE_NIL and (int(spec.usage) & PROPERTY_USAGE_EDITOR) != 0 \
						and label != "script" and not label.begins_with("resource_") and label not in exclusions:
					properties.append(label)
		if object is AbilityDefinition:
			var barrage := AbilitySchema.is_ground_barrage(object)
			var legacy_keys := PackedStringArray(AbilitySchema.keys(object.execution_profile, barrage)) if object.delivery == null \
				else PackedStringArray(object.execution_profile.keys())
			var managed: PackedStringArray = PackedStringArray() if object.delivery == null else object.delivery.profile_keys()
			for key: String in legacy_keys:
				if key in managed:
					continue
				var spec := AbilitySchema.field(key, barrage)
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
	var new_record: Button = _layout.get_node("%NewRecord")
	new_record.visible = _category.get("creatable", false)
	new_record.tooltip_text = "Create a new record in %s. The file is created when you save." % _record_heading.text
	_refresh_records()


func _open_new_record(kind := "", on_saved := Callable(), directory := "") -> void:
	_new_record_kind = kind if not kind.is_empty() else _category.get("class_name", "")
	_new_record_directory = directory
	_new_record_callback = on_saved
	var caption := {"AbilityDefinition": "ability", "EffectDefinition": "Magic Effect", "CardDefinition": "card"}
	_new_record_dialog.title = "New " + str(caption.get(_new_record_kind, "record"))
	_new_record_dialog.get_node("%RecordName").text = ""
	_new_record_dialog.get_node("%RecordId").text = ""
	_new_record_dialog.get_node("%RecordId").placeholder_text = ""
	_new_record_dialog.get_node("%RecordError").hide()
	_new_record_dialog.popup_centered()
	_new_record_dialog.get_node("%RecordName").grab_focus()


func _confirm_new_record() -> void:
	var name: String = _new_record_dialog.get_node("%RecordName").text
	var id: String = _new_record_dialog.get_node("%RecordId").text
	var error := _create_record(_new_record_kind, name, id, _new_record_callback, _new_record_directory)
	if error.is_empty():
		_new_record_dialog.hide()
	else:
		var error_label: Label = _new_record_dialog.get_node("%RecordError")
		error_label.text = error
		error_label.add_theme_color_override("font_color", Style.ERROR)
		error_label.show()


static func _record_slug(name: String) -> String:
	var slug := RegEx.create_from_string("[^a-z0-9]+").sub(name.to_lower(), "_", true)
	return slug.strip_edges().trim_prefix("_").trim_suffix("_")


func _create_record(kind: String, display_name: String, id: String, on_saved := Callable(), directory := "") -> String:
	display_name = display_name.strip_edges()
	id = id.strip_edges()
	if id.is_empty():
		id = _record_slug(display_name)
	if display_name.is_empty():
		return "Enter a display name."
	if RegEx.create_from_string("^[a-z0-9]+(?:_[a-z0-9]+)*$").search(id) == null:
		return "Use lowercase letters, digits, and single underscores between words in the record ID."
	var draft: Resource
	var root: String
	var category: String
	match kind:
		"AbilityDefinition":
			var ability := AbilityDefinition.new()
			ability.uses_effect_items = true
			draft = ability
			root = Catalog.ABILITIES
			category = "Abilities"
		"EffectDefinition":
			draft = EffectDefinition.new()
			root = Catalog.EFFECTS
			category = "Effects"
		"CardDefinition":
			var card := CardDefinition.new()
			card.training_only = true
			draft = card
			root = Catalog.CARDS
			category = "Cards"
		_:
			return "Choose Abilities, Magic Effects, or Cards to create a record."
	for row: Dictionary in Catalog.describe_records({"directory": root, "class_name": kind}, null):
		if row.id == id:
			return "A record already uses that ID."
	for source: Resource in _drafts.values():
		if source.get_script() == draft.get_script() and str(source.get("id")) == id:
			return "A draft already uses that ID."
	var path := (directory if not directory.is_empty() else root).path_join(id + ".tres")
	if FileAccess.file_exists(path) or _drafts.has(path):
		return "A source or draft already uses that path."
	draft.set("id", StringName(id))
	draft.set("display_name", display_name)
	_drafts[path] = draft
	_hashes[path] = ""
	_watch_draft_value(draft, path, draft.get_instance_id())
	_mark_modified(path)
	if on_saved.is_valid():
		_created_record_callbacks[path] = on_saved
		_open_linked_record.call_deferred(path, display_name)
	else:
		browse_reference(category, path)
	return ""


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
	_linked.get_node("%RagdollUndo").pressed.connect(_undo_ragdoll.bind(false))
	_linked.get_node("%RagdollRedo").pressed.connect(_undo_ragdoll.bind(true))
	_linked.get_node("%RagdollSaveAs").pressed.connect(_choose_ragdoll_save_as)
	_linked.get_node("%ReferenceFilter").text_changed.connect(_filter_linked_properties)
	_linked_review = ConfirmationDialog.new()
	_linked_review.title = "Reload linked record"
	_linked_review.ok_button_text = "Discard draft and reload"
	_linked_review.confirmed.connect(_reload_linked_source)
	_linked.add_child(_linked_review)


func _build_resource_form(parent: Control, resource: Resource, path: String,
		excluded := PackedStringArray()) -> ResourceForm:
	var form := ResourceForm.new()
	form.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(form)
	form.build(resource, _form_changed.bind(path, resource.get_instance_id()), _open_linked_record, excluded)
	return form


func _form_changed(path: String, draft_id: int) -> void:
	var draft := _drafts.get(path) as Resource
	if draft != null and draft.get_instance_id() == draft_id:
		_watch_draft_value(draft, path, draft_id)
		_mark_modified(path)


func _open_enemy_ability(path: String, display_name: String) -> void:
	_open_linked_record(path, display_name, "Enemies  /  " + _details_heading.text)


func _open_enemy_ability_creation(on_saved: Callable, directory: String) -> void:
	_open_new_record("AbilityDefinition", on_saved, directory)


func _open_enemy_ragdoll(path: String) -> void:
	_open_linked_record(path, "Ragdoll setup", "Enemies  /  " + _details_heading.text)


func _resource_title(resource: Resource, path: String) -> String:
	var caption := resource.resource_name
	var display_name: Variant = resource.get("display_name")
	if display_name is String and not display_name.is_empty():
		caption = display_name
	return caption if not caption.is_empty() else path.get_file().get_basename().capitalize()


func _open_linked_record(path: String, display_name := "", context := "", effect_prefix := "") -> bool:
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
		if path == _linked_path and effect_prefix == _linked_page.effect_prefix:
			return true
		_linked_history.append(_linked_page)
	else:
		_settle_field(self)
		_linked_history.clear()
		_linked_context = context if not context.is_empty() else _details_heading.text
	_present_linked_record(LinkedPage.new(path, display_name, effect_prefix), draft)
	if not already_open:
		var ragdoll := draft is EnemyRagdollProfile
		var dimensions := Vector2i(_scaled(1440), _scaled(820)) if ragdoll else Vector2i(_scaled(740), _scaled(710))
		_linked.popup_centered_clamped(dimensions, 0.88)
	return true


func _restore_linked_editor() -> void:
	if visible and _resume_linked_editor and is_instance_valid(_linked):
		_resume_linked_editor = false
		_linked.show()
		_linked.grab_focus()


func _present_linked_record(page: LinkedPage, resource: Resource) -> void:
	var same_record := _linked_path == page.path and _linked_page.effect_prefix == page.effect_prefix
	_linked_page = page
	var path := page.path
	var heading := page.display_name if not page.display_name.is_empty() else _resource_title(resource, path)
	if resource is EnemyRagdollProfile:
		heading = "Ragdoll setup"
	_linked.title = heading + " · RPG Workbench"
	_linked.get_node("%ReferenceTitle").text = heading
	_linked.get_node("%ReferenceContext").text = _linked_context
	var source: Label = _linked.get_node("%ReferenceSource")
	source.text = path.trim_prefix("res://")
	source.tooltip_text = path
	_linked.get_node("%ReferenceBack").visible = not _linked_history.is_empty()
	var content: VBoxContainer = _linked.get_node("%ReferenceForm")
	for child in content.get_children():
		content.remove_child(child)
		child.queue_free()
	_linked_form = null
	var filter: LineEdit = _linked.get_node("%ReferenceFilter")
	if not same_record:
		filter.text = ""
	var scroll: ScrollContainer = _linked.get_node("%ReferenceScroll")
	scroll.visible = resource is not EnemyRagdollProfile
	if resource is EnemyRagdollProfile:
		var mount: Control = _linked.get_node("%ReferenceRagdoll")
		if _linked_ragdoll == null:
			_linked_ragdoll = RagdollEditor.instantiate()
			mount.add_child(_linked_ragdoll)
		mount.show()
		_linked_ragdoll.configure(_active_path(), resource, _ragdoll_form_changed.bind(path, resource.get_instance_id()), _modified.has(path))
	else:
		_clear_linked_ragdoll()
		_add_record_references(content, path, resource)
		_add_card_art(content, resource)
		var excluded := PackedStringArray()
		if not page.effect_prefix.is_empty():
			excluded = _exclude_other_properties(resource, Catalog.legendary_effect_fields(resource, page.effect_prefix))
		elif _linked_context.begins_with("Weapons  / "):
			if path == Catalog.WEAPON_DAMAGE:
				var family := Catalog.weapon_family(_active_path())
				excluded = PackedStringArray(["two_handed_charge", "two_handed_cleave"] if family == "staff" else ["staff_fork_damage"])
			elif path == Catalog.ATTACK_TEMPO:
				excluded = PackedStringArray(["soul_hunger_attack_speed"])
			elif path == Catalog.MELEE_CONTACT:
				excluded = PackedStringArray(["families"])
		_linked_form = _build_resource_form(content, resource, path, excluded)
	_filter_linked_properties(filter.text)
	if not same_record:
		scroll.scroll_vertical = 0
	_refresh_linked_status()


func _back_linked_record() -> void:
	if _linked_history.is_empty():
		return
	_settle_field(_linked)
	var index := _linked_history.size() - 1
	var page := _linked_history[index]
	var draft := _load_source(page.path)
	if draft == null:
		_set_linked_status("Could not reopen the previous linked record.", Style.ERROR)
		return
	_linked_history.remove_at(index)
	_present_linked_record(page, draft)


func _close_linked_editor() -> void:
	_settle_field(_linked)
	_linked.hide()
	_clear_linked_ragdoll()
	_linked_page = LinkedPage.new("")
	_linked_history.clear()


func _clear_linked_ragdoll() -> void:
	if _linked_ragdoll == null:
		return
	var mount: Control = _linked.get_node("%ReferenceRagdoll")
	mount.hide()
	mount.remove_child(_linked_ragdoll)
	_linked_ragdoll.queue_free()
	_linked_ragdoll = null


func _linked_input(event: InputEvent) -> void:
	if _linked_review.visible or event is not InputEventKey or not event.pressed or event.echo:
		return
	if event.keycode == KEY_ESCAPE:
		if _linked_ragdoll == null or not _linked_ragdoll.cancel_viewport_interaction():
			_close_linked_editor()
	elif _linked_ragdoll != null and (event.ctrl_pressed or event.meta_pressed) and event.keycode in [KEY_Z, KEY_Y]:
		_undo_ragdoll(event.shift_pressed or event.keycode == KEY_Y)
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
	if is_instance_valid(_linked_ragdoll):
		_linked_ragdoll.set_filter(query)


func _ragdoll_form_changed(dirty: bool, path: String, draft_id: int) -> void:
	if dirty:
		_form_changed(path, draft_id)
	else:
		_modified.erase(path)
		_refresh_status()
		_refresh_linked_status()


func _undo_ragdoll(redo: bool) -> void:
	_settle_field(_linked)
	if _linked_ragdoll != null:
		_linked_ragdoll.cancel_viewport_interaction()
		if redo:
			_linked_ragdoll.redo()
		else:
			_linked_ragdoll.undo()


func _choose_ragdoll_save_as() -> void:
	_settle_field(_linked)
	var picker := FileDialog.new()
	picker.title = "Save a copy of the ragdoll profile"
	picker.access = FileDialog.ACCESS_RESOURCES
	picker.file_mode = FileDialog.FILE_MODE_SAVE_FILE
	picker.filters = PackedStringArray(["*.tres ; Ragdoll profile"])
	picker.current_dir = _linked_path.get_base_dir()
	picker.current_file = _linked_path.get_file().get_basename() + "_copy.tres"
	picker.file_selected.connect(func(path: String) -> void:
		_save_ragdoll_copy(path)
		picker.queue_free())
	picker.canceled.connect(picker.queue_free)
	_linked.add_child(picker)
	picker.popup_centered_clamped(Vector2i(_scaled(660), _scaled(510)))


func _save_ragdoll_copy(path: String) -> void:
	var draft := _drafts.get(_linked_path) as EnemyRagdollProfile
	if draft == null:
		return
	if not path.begins_with("res://") or not path.ends_with(".tres") or FileAccess.file_exists(path):
		_set_linked_status("Choose a new .tres file for the profile copy.", Style.ERROR)
		return
	var error := draft.validation_error()
	if not error.is_empty():
		_set_linked_status(error, Style.ERROR)
		return
	var copy := RagdollForm.copy_profile(draft)
	var result := ResourceSaver.save(copy, path)
	if result != OK:
		_set_linked_status("Could not save the profile copy. %s" % error_string(result), Style.ERROR)
		return
	var filesystem := EditorInterface.get_resource_filesystem()
	if filesystem != null and not filesystem.is_scanning():
		filesystem.update_file(path)
	_set_linked_status("Saved copy · " + path.get_file(), Style.ACCENT)


func _ability_owners(path: String) -> Array[Dictionary]:
	var enemy_route := _sections_by_id.get(Catalog.ENEMY_SCENES) as TreeItem
	if enemy_route == null:
		return []
	return EnemyLinks.owners_for(path, Catalog.describe_records(enemy_route.get_metadata(0), null))


func _add_record_references(parent: VBoxContainer, path: String, resource: Resource) -> void:
	var owners: Array[Dictionary] = []
	if resource is AbilityDefinition:
		owners = _ability_owners(path)
		for owner: Dictionary in owners:
			owner["category"] = "Enemy scenes and stats"
	elif resource is AbilityDelivery or resource is AbilityPresentation or resource is AbilityProjectile \
			or resource is RPGSoundCue or resource is EffectDefinition:
		owners = Catalog.related_records(path)
	if owners.is_empty():
		return
	var caption := _heading("Used by", 13)
	caption.tooltip_text = "Saved records that reference this source. Click to open its shared editor."
	parent.add_child(caption)
	var links := HFlowContainer.new()
	parent.add_child(links)
	for owner: Dictionary in owners:
		var button := Button.new()
		button.text = str(owner.name)
		button.theme_type_variation = &"WorkbenchQuiet"
		button.tooltip_text = "Open %s · %s" % [owner.category, owner.path]
		if owner.category == "Enemy scenes and stats":
			button.pressed.connect(_browse_enemy_reference.bind(str(owner.path)))
		else:
			button.pressed.connect(_open_linked_record.bind(str(owner.path), str(owner.name), str(owner.category)))
		links.add_child(button)


func _browse_enemy_reference(path: String) -> void:
	if _linked.visible:
		_close_linked_editor()
	_last_tabs[path] = ENEMY_TABS.find("Abilities")
	browse_reference("Enemy scenes and stats", path)


func _add_card_art(parent: VBoxContainer, resource: Resource) -> void:
	if resource is CardDefinition:
		var viewer := Preview.new()
		viewer.add_icon(CardFace.art_texture(resource.art_index), "Card illustration")
		parent.add_child(viewer)


func _refresh_records(refresh_index := true) -> void:
	var previous: Dictionary = _record
	if refresh_index:
		var resource := _load_source(_category.get("path", "")) if not _category.get("scene", false) else null
		_record_index = Catalog.describe_records(_category, resource)
		if _category.get("creatable", false):
			for path: String in _modified:
				var draft := _drafts[path]
				var script := draft.get_script() as Script
				if not FileAccess.file_exists(path) and script != null \
						and script.get_global_name() == _category.class_name:
					_record_index.append({"name": draft.get("display_name"), "id": str(draft.get("id")), "path": path})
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
		item.set_tooltip_text(0, entry.get("help", label if entry.id.is_empty() else "%s · %s" % [label, entry.id]))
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
	if not _record.has("simulator") and not _record.get("scene", false) and not _category.has("field") and not _category.has("fields"):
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
	var empty_enemy_roster: bool = _category.get("directory") == Catalog.ENEMY_SCENES and _record_index.is_empty()
	var heading := "No enemy scenes" if empty_enemy_roster else "No matching records"
	if not _record.is_empty():
		heading = _display_record(_category, _record)
	_details_heading.text = heading
	var group_name: String = _category.get("group", "Workspace")
	var category_name := Catalog.category_label(_category)
	_breadcrumb.text = group_name if group_name == category_name else "%s  /  %s" % [group_name, category_name]
	_breadcrumb.tooltip_text = _breadcrumb.text
	_source_label.text = _category.get("description", "")
	_source_label.tooltip_text = _source_label.text + ("\n" + path if not path.is_empty() else "")
	var edit_source := _active_save_path()
	if is_scene and not edit_source.is_empty():
		_source_label.tooltip_text += "\nEditing " + edit_source
	_scene_button.visible = is_scene
	_scene_button.tooltip_text = "Open %s in the Godot scene editor." % path
	_tabs.hide()
	for tab: Node in _tabs.get_children():
		_tabs.remove_child(tab)
		tab.queue_free()
	_property_filter.text = ""
	_property_toolbar.hide()
	_fields_scroll.show()
	_simulators.hide()
	_refresh_status()
	if _record.has("simulator"):
		_show_simulator(record)
		return
	if is_scene:
		_build_scene_tabs(path)
		return
	if _record.is_empty() or resource == null:
		if not path.is_empty() and resource == null:
			_set_status("The source could not be loaded.", Style.ERROR)
		elif empty_enemy_roster:
			var empty_hint := _heading("Enemy scenes added under scenes/enemies appear here.", 14)
			empty_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			_field_panel.add_child(empty_hint)
		elif _category.has("name"):
			_field_panel.add_child(_heading("Change the record filter or use Quick find.", 14))
		return
	var field: StringName = _category.get("field", &"")
	var effect_prefix: String = _record.get("effect_prefix", "")
	if not effect_prefix.is_empty():
		_build_typed_subset(resource, path, Catalog.legendary_effect_fields(resource, effect_prefix))
	elif _category.get("typed_fields", false):
		_build_typed_subset(resource, path, _category.fields)
	elif _category.has("fields"):
		_build_subset(resource, path)
	elif field.is_empty():
		_property_toolbar.show()
		_add_record_references(_field_panel, path, resource)
		_add_card_art(_field_panel, resource)
		var exclusions := PackedStringArray(_category.get("exclude_fields", []))
		_resource_form = _build_resource_form(_field_panel, resource, path, exclusions)
		if path == Catalog.INVENTORY_ITEM_STYLE:
			_inventory_appearance.bind_style(resource)
			_inventory_appearance.show()
	else:
		_build_record(resource, path, field, _record.key)


func _show_simulator(record: Dictionary) -> void:
	var path: String = record.simulator
	var view := _simulator_views.get(path) as Control
	if view == null:
		var scene := load(path) as PackedScene
		if scene == null:
			_set_status("This simulator could not be opened.", Style.ERROR)
			return
		view = scene.instantiate() as Control
		view.size_flags_vertical = Control.SIZE_EXPAND_FILL
		_simulators.add_child(view)
		_simulator_views[path] = view
		if view.has_method(&"configure"):
			var inputs := {}
			for draft_path: String in _modified:
				var draft := _drafts.get(draft_path) as Resource
				if draft != null:
					inputs[draft_path] = draft.duplicate_deep(Resource.DEEP_DUPLICATE_INTERNAL)
			view.call(&"configure", inputs)
	for other: Control in _simulator_views.values():
		other.visible = other == view
	_fields_scroll.hide()
	_source_label.text = record.help
	_source_label.tooltip_text = record.help
	_simulators.show()


func _build_scene_tabs(path: String) -> void:
	if path == Catalog.PLAYER_SCENE:
		_field_panel.add_child(_heading("Movement and charge are authored on the Player node.", 14))
		return
	var scene := ResourceLoader.load(path, "PackedScene") as PackedScene
	if scene == null:
		return
	var is_enemy := path.begins_with(Catalog.ENEMY_SCENES + "/")
	var names := Catalog.weapon_tabs(path)
	if names.is_empty():
		names = PackedStringArray(ENEMY_TABS if is_enemy else ["Model"])
		if ResourceLoader.exists(path.get_basename() + "_motion.tres"):
			names.append("Animation")
	var selected := clampi(_last_tabs.get(path, 0), 0, names.size() - 1)
	if names.size() > 1:
		_tabs.show()
		var group := ButtonGroup.new()
		for index: int in names.size():
			var tab := Button.new()
			tab.text = names[index]
			tab.toggle_mode = true
			tab.button_group = group
			tab.button_pressed = index == selected
			tab.theme_type_variation = &"WorkbenchTab"
			tab.pressed.connect(_select_scene_tab.bind(path, index))
			_tabs.add_child(tab)
	var family := Catalog.weapon_family(path)
	match names[selected]:
		"Abilities":
			var ability_table := EnemyRecord.instantiate()
			var draft := _load_enemy_loadout(scene)
			ability_table.configure(scene, _open_enemy_ability, draft,
				_form_changed.bind(path, draft.get_instance_id()), _open_enemy_ability_creation)
			_field_panel.add_child(ability_table)
		"Ragdoll":
			_add_enemy_ragdoll_link(scene)
		"Bone Damage":
			_add_enemy_bone_damage(scene)
		"Combat":
			_add_weapon_combat(family)
		"Hit feedback":
			var shake_path := Catalog.weapon_hit_shake_source(path)
			var shake_draft := _load_source(shake_path)
			if shake_draft == null:
				return
			var shake := WeaponHitShake.new()
			shake.name = &"WeaponHitShake"
			shake.configure(scene, family, shake_draft,
				_mark_modified.bind(shake_path), _hit_shake_state)
			_field_panel.add_child(shake)
		"Hit stop":
			_add_weapon_hit_stop(family)
		"Attack timing":
			var viewer := Preview.new()
			viewer.offer_scene(scene, "Preview model", false)
			var timing := WeaponTiming.new()
			timing.configure(scene, viewer, func() -> void: _open_animation_player(path))
			_field_panel.add_child(timing)
			_field_panel.add_child(viewer)
		"Lethal impact":
			var source := _active_save_path()
			var resource := _load_source(source)
			if resource == null:
				return
			var impact := WeaponImpact.instantiate()
			_field_panel.add_child(impact)
			impact.configure(scene, family, resource, _form_changed.bind(source, resource.get_instance_id()),
				_weapon_impact_state)
		"Motion":
			var source := _active_save_path()
			var resource := _load_source(source)
			if resource == null:
				return
			_field_panel.add_child(_heading("Shared first-person sway, gait, and air motion", 14))
			_property_toolbar.show()
			_resource_form = _build_resource_form(_field_panel, resource, source)
		"Base items":
			_add_weapon_base_items(family)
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


func _add_weapon_combat(family: String) -> void:
	var links := HFlowContainer.new()
	_field_panel.add_child(links)
	var abilities := "res://shared/combat/abilities/"
	if family == "staff":
		_add_weapon_link(links, "Staff Bolt", abilities + "staff_bolt.tres", "Edit the staff's shared light attack ability.")
		_add_weapon_link(links, "Forked Staff Bolt", abilities + "forked_staff_bolt.tres",
			"Edit the staff's shared charged attack ability.")
	else:
		_add_weapon_link(links, "Light Attack", abilities + "light_attack.tres", "Edit the shared light melee attack ability.")
		_add_weapon_link(links, "Charged Attack", abilities + "heavy_attack.tres", "Edit the shared charged melee attack ability.")
		_add_weapon_link(links, "Shared melee rules", Catalog.MELEE_CONTACT, "Edit contact angles and shared cleave rules.")
		_add_weapon_link(links, "Guard & stamina", Catalog.STAMINA, "Edit shared guard and stamina tuning.")
	if family == "staff" or family.ends_with("_2h"):
		_add_weapon_link(links, "Damage rules", Catalog.WEAPON_DAMAGE,
			"Edit the shared damage coefficients used by this weapon.")
	_add_weapon_link(links, "Attack tempo", Catalog.ATTACK_TEMPO, "Edit the player-wide attack speed cap.")
	var source := _active_save_path()
	var melee_contact := _load_source(source)
	if melee_contact == null or not melee_contact.families.has(family):
		return
	_field_panel.add_child(_heading("Melee reach and cleave", 14))
	var contact: Dictionary = melee_contact.families[family]
	var tuning := contact.duplicate(true)
	tuning.erase("name")
	_add_fields(tuning, func(next: Dictionary) -> void:
		melee_contact.families[family] = {"name": contact.name}.merged(next)
		_mark_modified(source), &"families", family)


func _add_weapon_link(parent: Control, caption: String, path: String, help: String) -> void:
	var button := Button.new()
	button.text = caption
	Fields.describe_control(button, caption, "%s\n%s" % [help, path])
	button.pressed.connect(_open_linked_record.bind(path, caption, "Weapons  /  " + _details_heading.text))
	parent.add_child(button)


func _add_weapon_hit_stop(family: String) -> void:
	var source := _active_save_path()
	var tuning := _load_source(source)
	if tuning == null:
		return
	var profile: WeaponHitStopProfile = tuning.profile(family)
	if profile == null:
		profile = WeaponHitStopProfile.new()
	_property_toolbar.show()
	_resource_form = ResourceForm.new()
	_field_panel.add_child(_resource_form)
	_resource_form.build(profile, func() -> void:
		if tuning.profile(family) != profile:
			tuning.set_profile(family, profile)
		_form_changed(source, tuning.get_instance_id()))


func _add_weapon_base_items(family: String) -> void:
	var gear := _load_source(Catalog.GEAR)
	if gear == null:
		return
	var view := WeaponBaseItems.instantiate()
	_field_panel.add_child(view)
	var choice: OptionButton = view.get_node("%Base")
	var mount: VBoxContainer = view.get_node("%Form")
	var help := "Select the base item whose authored stats and implicit modifiers you want to edit."
	Fields.describe_control(view.get_node("%BaseLabel"), "Base item", help)
	Fields.describe_control(choice, "Base item", help)
	var selected := 0
	for index in gear.bases.size():
		var entry: Dictionary = gear.bases[index]
		if entry.get("type", "") != family:
			continue
		var item := choice.item_count
		choice.add_item(str(entry.get("name", entry.id)))
		choice.set_item_metadata(item, index)
		if _weapon_base_by_family.get(family, "") == str(entry.id):
			selected = item
	if choice.item_count == 0:
		choice.disabled = true
		mount.add_child(_heading("No base items use this weapon family.", 14))
		return
	var select_base := func(index: int) -> void:
		_settle_field(self)
		var slot: int = choice.get_item_metadata(index)
		_weapon_base_by_family[family] = gear.bases[slot].id
		for child in mount.get_children():
			mount.remove_child(child)
			child.queue_free()
		_build_record(gear, Catalog.GEAR, &"bases", slot, mount)
	choice.item_selected.connect(select_base)
	choice.select(selected)
	select_base.call(selected)


func _add_enemy_bone_damage(scene: PackedScene) -> void:
	var owner_path := _active_path()
	var source := BoneDamageProfile.source_for_scene(owner_path)
	var profile := _load_source(source) as BoneDamageProfile
	if profile == null:
		if FileAccess.file_exists(source):
			_field_panel.add_child(_heading("The saved Bone Damage resource could not be opened."))
			return
		profile = BoneDamageProfile.new()
		_drafts[source] = profile
		_hashes[source] = ""
		_watch_draft_value(profile, source, profile.get_instance_id())
	var editor := EnemyBoneDamage.instantiate()
	_field_panel.add_child(editor)
	_fields_scroll.resized.connect(editor.fit_preview.bind(_fields_scroll))
	editor.fit_preview(_fields_scroll)
	editor.bone_selected.connect(func(bone: StringName) -> void: _enemy_damage_bones[owner_path] = bone)
	editor.configure(scene, profile, _enemy_damage_bones.get(owner_path, &""))


func _add_enemy_ragdoll_link(scene: PackedScene) -> void:
	var source := EnemyLinks.ragdoll_profile_source(scene)
	if source.is_empty():
		var help := _heading("Use Open scene to assign a standalone Ragdoll Profile on the enemy's root node, then reopen this tab.")
		help.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_field_panel.add_child(help)
		return
	var open := Button.new()
	open.text = "Open ragdoll setup"
	open.theme_type_variation = &"WorkbenchPrimary"
	open.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	Fields.describe_control(open, open.text, "Open the enemy's collision bodies, joints, and isolated physics preview.")
	open.pressed.connect(_open_enemy_ragdoll.bind(source))
	_field_panel.add_child(open)
	var label := _heading(source.trim_prefix("res://"))
	label.theme_type_variation = &"WorkbenchMuted"
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	label.tooltip_text = source
	_field_panel.add_child(label)


func _select_scene_tab(path: String, index: int) -> void:
	if _last_tabs.get(path, 0) != index:
		_last_tabs[path] = index
		_show_record(_record)
		if index < _tabs.get_child_count():
			_tabs.get_child(index).grab_focus()


func _exclude_other_properties(resource: Resource, fields: Array) -> PackedStringArray:
	var exclusions := PackedStringArray()
	for spec: Dictionary in resource.get_property_list():
		if StringName(spec.name) not in fields:
			exclusions.append(String(spec.name))
	return exclusions


func _build_typed_subset(resource: Resource, path: String, fields: Array) -> void:
	_property_toolbar.show()
	_resource_form = _build_resource_form(_field_panel, resource, path, _exclude_other_properties(resource, fields))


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


func _build_record(resource: Resource, path: String, field: StringName, key: Variant,
		panel: VBoxContainer = null) -> void:
	if _category.get("tier", false):
		var values := {"level": resource.tier_levels[key], "multiplier": resource.tier_multipliers[key]}
		var write_tier := func(next: Dictionary) -> void:
			resource.tier_levels[key] = int(next.level)
			resource.tier_multipliers[key] = float(next.multiplier)
			_mark_modified(path)
		_add_fields(values, write_tier, field, "", panel)
		return
	var collection: Variant = resource.get(field)
	var effect_link: Button
	if field == &"legendaries":
		effect_link = _add_legendary_effect_link(collection[key])
	var write := func(next: Variant) -> void:
		collection[key] = next
		_watch_draft_value(next, path, resource.get_instance_id())
		_mark_modified(path)
		if is_instance_valid(effect_link):
			_update_legendary_effect_link(effect_link, str(next.get("effect", "")))
	var record: Variant = collection[key]
	if field == &"legendaries":
		record = record.duplicate(true)
		record["drop_weight"] = float(record.get("drop_weight", 1.0))
		record["effect"] = str(record.get("effect", ""))
		record["affix_tier"] = int(record.get("affix_tier", 4))
		record["stat_ranges"] = record.get("stat_ranges", {})
	_add_fields(record, write, field, str(_record.name), panel)


func _add_legendary_effect_link(record: Dictionary) -> Button:
	var button := Button.new()
	button.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	button.theme_type_variation = &"WorkbenchQuiet"
	button.pressed.connect(func() -> void:
		var effect: Dictionary = Catalog.LEGENDARY_EFFECTS.get(button.get_meta(&"effect_id", ""), {})
		if not effect.is_empty():
			_open_linked_record(effect.path, effect.name, "", effect.prefix))
	_field_panel.add_child(button)
	_update_legendary_effect_link(button, str(record.get("effect", "")))
	return button


func _update_legendary_effect_link(button: Button, effect_id: String) -> void:
	var effect: Dictionary = Catalog.LEGENDARY_EFFECTS.get(effect_id, {})
	button.visible = not effect.is_empty()
	button.set_meta(&"effect_id", effect_id)
	if button.visible:
		button.text = "Edit effect · " + str(effect.name)
		button.tooltip_text = "Edit the corresponding gameplay effect shared by legendary items.\n" + str(effect.path)


func _add_fields(values: Variant, write: Callable, kind: StringName, key: String,
		panel: VBoxContainer = null) -> void:
	var parent := _field_panel if panel == null else panel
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
			parent.add_child(viewer)
	var form := Fields.new()
	form.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var route_fields: Array = _category.get("fields", [])
	if not (&"life_by_level" in route_fields or &"power_by_level" in route_fields):
		form.custom_maximum_size.x = _scaled(420 if _single_record else 560)
	parent.add_child(form)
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
	if not _record.get("scene", false):
		return path
	if path.begins_with(Catalog.ENEMY_SCENES + "/"):
		match _last_tabs.get(path, 0):
			0: return path
			3: return BoneDamageProfile.source_for_scene(path)
	var tabs := Catalog.weapon_tabs(path)
	if tabs.is_empty():
		return ""
	return Catalog.weapon_tab_source(path, tabs[clampi(_last_tabs.get(path, 0), 0, tabs.size() - 1)])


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
	if path.is_empty():
		return null
	if _modified.has(path):
		return _drafts.get(path)
	if not ResourceLoader.exists(path):
		return null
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


func _load_enemy_loadout(scene: PackedScene) -> EnemyLoadout:
	var path := scene.resource_path
	var draft := _drafts.get(path) as EnemyLoadout
	var disk_hash := FileAccess.get_sha256(path)
	if draft != null and (_modified.has(path) or _hashes.get(path, "") == disk_hash):
		return draft
	draft = EnemyLoadout.from_scene(scene) as EnemyLoadout
	_drafts[path] = draft
	_hashes[path] = disk_hash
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
	if enemy_record and not editable:
		_save_button.tooltip_text = "Open an ability or ragdoll setup to save edits to its linked source."
	_reload_button.tooltip_text = "Reload %s from disk." % name if editable else "Reload scene edits from the Godot editor."
	if _record.has("simulator"):
		_save_button.tooltip_text = "Simulation inputs are temporary."
		_reload_button.tooltip_text = "Use the simulator's controls to change its inputs."
	var count := _modified.size()
	if _modified.has(path):
		_set_status("Unsaved changes · " + name, Style.AMBER)
	elif editable:
		_set_status("Source · " + name, Style.MUTED)
	elif enemy_record:
		_set_status("Ability and ragdoll edits save to their linked sources", Style.MUTED)
	elif _record.get("scene", false):
		_set_status("Scene edits are saved in Godot", Style.MUTED)
	elif _record.has("simulator"):
		_set_status("Temporary simulation inputs", Style.MUTED)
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
	var disk_hash := FileAccess.get_sha256(path) if FileAccess.file_exists(path) else ""
	if disk_hash != _hashes[path]:
		return "Source changed on disk. Draft retained. Review it before reloading."
	if resource is EnemyLoadout:
		var error: String = resource.save_scene(path)
		if not error.is_empty():
			return error
	else:
		var error := Validation.check(path, resource, _load_source(Catalog.GEAR))
		if not error.is_empty():
			return error
		if not DirAccess.dir_exists_absolute(path.get_base_dir()):
			var directory_error := DirAccess.make_dir_recursive_absolute(path.get_base_dir())
			if directory_error != OK:
				return "Could not create the record's directory. %s" % error_string(directory_error)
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
	var callback: Callable = _created_record_callbacks.get(path, Callable())
	_created_record_callbacks.erase(path)
	if callback.is_valid():
		callback.call(path)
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
	if path.is_empty():
		return false
	var missing_bone_damage := _drafts.get(path) is BoneDamageProfile and not FileAccess.file_exists(path)
	var new_record := _hashes.has(path) and _hashes[path].is_empty() and not FileAccess.file_exists(path)
	if not missing_bone_damage and not new_record and ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_REPLACE) == null:
		return false
	_drafts.erase(path)
	_modified.erase(path)
	_hashes.erase(path)
	_created_record_callbacks.erase(path)
	return true


func _refresh_linked_status() -> void:
	var name := _linked_path.get_file()
	var dirty := _modified.has(_linked_path)
	var save: Button = _linked.get_node("%ReferenceSave")
	save.disabled = not dirty
	save.tooltip_text = "Save every draft edit to %s. Ctrl+S" % name
	_linked.get_node("%ReferenceReload").tooltip_text = "Reload %s from disk." % name
	var is_ragdoll := _linked_ragdoll != null
	_linked.get_node("%RagdollUndo").visible = is_ragdoll
	_linked.get_node("%RagdollRedo").visible = is_ragdoll
	_linked.get_node("%RagdollSaveAs").visible = is_ragdoll
	if is_ragdoll:
		_linked.get_node("%RagdollUndo").disabled = not _linked_ragdoll.can_undo()
		_linked.get_node("%RagdollRedo").disabled = not _linked_ragdoll.can_redo()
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
		_linked_review.dialog_text = ("Discard the new draft %s?" % _linked_path.get_file()
			if not FileAccess.file_exists(_linked_path) else
			"Discard your unsaved changes to %s and reload it?" % _linked_path.get_file())
		_linked_review.popup_centered()
	else:
		_reload_linked_source()


func _reload_linked_source() -> void:
	var path := _linked_path
	var draft_only := not FileAccess.file_exists(path)
	if not _read_source_again(path):
		_set_linked_status("Could not reload the source.", Style.ERROR)
		return
	if draft_only:
		if _linked_history.is_empty():
			_close_linked_editor()
		else:
			_back_linked_record()
		_refresh_records()
		return
	_refresh_linked_source()
	_set_linked_status("Reloaded " + path.get_file(), Style.ACCENT)


func _refresh_linked_source() -> void:
	var path := _linked_path
	_refresh_records()
	var draft := _load_source(path)
	if draft != null:
		_present_linked_record(_linked_page, draft)


func _heading(message: String, font_size := 14) -> Label:
	var heading := Label.new()
	heading.text = message
	heading.add_theme_font_size_override("font_size", _scaled(font_size))
	return heading


func _scaled(value: int) -> int:
	return roundi(EditorInterface.get_editor_scale() * value)

