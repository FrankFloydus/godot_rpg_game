@tool
extends RefCounted

const PAGE := Color("#18191d")
const SIDEBAR := Color("#121317")
const RECORDS := Color("#15161a")
const SURFACE := Color("#1e2026")
const BORDER := Color("#2d2f38")
const TEXT := Color("#ececf1")
const MUTED := Color("#a3a5b2")
const ACCENT := Color("#b4a9ff")
const AMBER := Color("#e8bf83")
const ERROR := Color("#f6a8ad")

const HOVER := Color("#252731")
const SELECTED := Color("#2d2941")
const FOCUS := Color("#8370e8")
const PRIMARY := Color("#644ccc")
const DIVIDER := Color("#25272e")
const DISABLED := Color("#818390")


static func build(source: Theme, scale: float) -> Theme:
	var result := Theme.new()
	if source != null:
		result.default_base_scale = source.default_base_scale
		result.default_font = source.default_font
		if source.has_icon("Search", "EditorIcons"):
			result.set_icon("Search", "EditorIcons", source.get_icon("Search", "EditorIcons"))
	result.default_font_size = roundi(14 * scale)
	for type: String in ["Label", "Button", "LineEdit", "OptionButton", "TextEdit", "Tree",
			"CheckBox", "CheckButton", "MenuButton", "TooltipLabel"]:
		result.set_color("font_color", type, TEXT)
		result.set_color("font_hover_color", type, TEXT)
		result.set_color("font_focus_color", type, TEXT)
		result.set_color("font_disabled_color", type, DISABLED)
	result.set_color("default_color", "RichTextLabel", TEXT)
	result.set_color("font_shadow_color", "TooltipLabel", Color.TRANSPARENT)
	result.set_stylebox("panel", "TooltipPanel", panel(SURFACE, BORDER, scale, 10))
	_shell(result, scale)
	_text(result, scale)
	_trees(result, scale)
	_controls(result, scale)
	_scrollbars(result, scale)
	return result


static func _shell(result: Theme, scale: float) -> void:
	result.set_stylebox("separator", "HSeparator", panel(DIVIDER))
	result.set_stylebox("separator", "VSeparator", panel(DIVIDER))
	result.set_constant("separation", "HSeparator", 1)
	result.set_constant("separation", "VSeparator", 1)
	result.set_stylebox("panel", "PanelContainer", panel(PAGE))
	result.set_stylebox("panel", "PopupPanel", panel(SURFACE, BORDER, scale))
	result.set_stylebox("panel", "PopupMenu", panel(SURFACE, BORDER, scale, 5))
	result.set_stylebox("hover", "PopupMenu", panel(SELECTED, Color.TRANSPARENT, scale, 5))
	result.set_stylebox("separator", "PopupMenu", panel(DIVIDER))
	result.set_color("font_color", "PopupMenu", TEXT)
	result.set_color("font_hover_color", "PopupMenu", TEXT)
	result.set_color("font_disabled_color", "PopupMenu", DISABLED)
	for variant: String in ["WorkbenchNavigation", "WorkbenchRecords", "WorkbenchCard"]:
		result.set_type_variation(variant, "PanelContainer")
	result.set_stylebox("panel", "WorkbenchNavigation", panel(SIDEBAR))
	result.set_stylebox("panel", "WorkbenchRecords", panel(RECORDS))
	result.set_stylebox("panel", "WorkbenchCard", panel(SURFACE, BORDER, scale, 12))


static func _text(result: Theme, scale: float) -> void:
	for spec: Array in [
		["WorkbenchHeading", TEXT, 24],
		["WorkbenchSectionLabel", MUTED, 12],
		["WorkbenchMuted", MUTED, 12],
		["WorkbenchRecordHeading", TEXT, 15],
		["WorkbenchBreadcrumb", MUTED, 13],
	]:
		result.set_type_variation(spec[0], "Label")
		result.set_color("font_color", spec[0], spec[1])
		result.set_font_size("font_size", spec[0], roundi(spec[2] * scale))


static func _trees(result: Theme, scale: float) -> void:
	result.set_color("guide_color", "Tree", Color.TRANSPARENT)
	result.set_color("relationship_line_color", "Tree", Color.TRANSPARENT)
	result.set_color("drop_position_color", "Tree", ACCENT)
	result.set_color("font_selected_color", "Tree", TEXT)
	result.set_color("font_hovered_color", "Tree", TEXT)
	result.set_color("font_hovered_selected_color", "Tree", TEXT)
	result.set_color("font_disabled_color", "Tree", DISABLED)
	result.set_font_size("font_size", "Tree", roundi(13 * scale))
	result.set_constant("v_separation", "Tree", roundi(4 * scale))
	result.set_constant("inner_item_margin_top", "Tree", roundi(3 * scale))
	result.set_constant("inner_item_margin_bottom", "Tree", roundi(3 * scale))
	result.set_constant("inner_item_margin_left", "Tree", roundi(6 * scale))
	result.set_constant("inner_item_margin_right", "Tree", roundi(6 * scale))
	result.set_constant("item_margin", "Tree", roundi(12 * scale))
	result.set_constant("draw_guides", "Tree", 0)
	result.set_constant("draw_relationship_lines", "Tree", 0)
	result.set_constant("scroll_max_sticky_items", "Tree", 0)
	result.set_stylebox("panel", "Tree", panel(Color.TRANSPARENT))
	result.set_stylebox("selected", "Tree", panel(SELECTED, Color.TRANSPARENT, scale))
	result.set_stylebox("selected_focus", "Tree", panel(SELECTED, FOCUS, scale))
	result.set_stylebox("hovered", "Tree", panel(HOVER, Color.TRANSPARENT, scale))
	result.set_stylebox("hovered_selected", "Tree", panel(SELECTED, Color.TRANSPARENT, scale))
	result.set_stylebox("hovered_selected_focus", "Tree", panel(SELECTED, FOCUS, scale))
	result.set_stylebox("cursor", "Tree", panel(Color.TRANSPARENT))
	result.set_stylebox("cursor_unfocused", "Tree", panel(Color.TRANSPARENT))
	result.set_stylebox("focus", "Tree", panel(Color.TRANSPARENT))
	result.set_stylebox("title_button_normal", "Tree", panel(SURFACE))
	result.set_stylebox("title_button_hover", "Tree", panel(HOVER))
	result.set_stylebox("title_button_pressed", "Tree", panel(SELECTED))
	result.set_color("title_button_color", "Tree", MUTED)
	result.set_type_variation("WorkbenchNavigationTree", "Tree")
	result.set_type_variation("WorkbenchRecordTree", "Tree")
	result.set_constant("v_separation", "WorkbenchNavigationTree", roundi(6 * scale))
	result.set_constant("v_separation", "WorkbenchRecordTree", roundi(5 * scale))


static func _controls(result: Theme, scale: float) -> void:
	for type: String in ["LineEdit", "TextEdit"]:
		result.set_color("font_placeholder_color", type, MUTED)
		result.set_color("font_selected_color", type, TEXT)
		result.set_color("selection_color", type, Color("#4c407a"))
		result.set_color("caret_color", type, ACCENT)
		result.set_color("clear_button_color", type, MUTED)
		result.set_color("clear_button_color_pressed", type, TEXT)
		result.set_stylebox("normal", type, panel(RECORDS, BORDER, scale, 10))
		result.set_stylebox("read_only", type, panel(PAGE, BORDER, scale, 10))
		result.set_stylebox("focus", type, panel(Color.TRANSPARENT, FOCUS, scale))
	for type: String in ["Button", "OptionButton", "MenuButton", "WorkbenchTab",
			"WorkbenchQuiet", "WorkbenchPrimary"]:
		_button(result, type, scale)
	_disclosure(result, scale)


static func _disclosure(result: Theme, scale: float) -> void:
	const TYPE := &"WorkbenchDisclosure"
	result.set_type_variation(TYPE, &"Button")
	result.set_stylebox("normal", TYPE, panel(RECORDS, DIVIDER, scale, 10))
	result.set_stylebox("pressed", TYPE, panel(SURFACE, DIVIDER, scale, 10))
	result.set_stylebox("hover", TYPE, panel(HOVER, BORDER, scale, 10))
	result.set_stylebox("hover_pressed", TYPE, panel(HOVER, BORDER, scale, 10))
	result.set_stylebox("focus", TYPE, panel(Color.TRANSPARENT, FOCUS, scale))
	result.set_color("font_color", TYPE, MUTED)
	result.set_color("font_pressed_color", TYPE, TEXT)
	result.set_color("font_hover_color", TYPE, TEXT)
	result.set_color("font_hover_pressed_color", TYPE, TEXT)
	result.set_color("font_focus_color", TYPE, TEXT)
	result.set_color("font_disabled_color", TYPE, DISABLED)


static func _button(result: Theme, type: String, scale: float) -> void:
	var quiet := type == "WorkbenchTab" or type == "WorkbenchQuiet"
	var primary := type == "WorkbenchPrimary"
	if type.begins_with("Workbench"):
		result.set_type_variation(type, "Button")
	result.set_stylebox("normal", type, panel(
		PRIMARY if primary else Color.TRANSPARENT if quiet else SURFACE,
		Color.TRANSPARENT if quiet or primary else BORDER, scale, 11))
	result.set_stylebox("hover", type, panel(
		Color("#745adb") if primary else HOVER, Color.TRANSPARENT if quiet or primary else BORDER, scale, 11))
	result.set_stylebox("pressed", type, panel(
		Color("#543fba") if primary else SELECTED, Color.TRANSPARENT if primary or quiet else BORDER, scale, 11))
	result.set_stylebox("disabled", type, panel(SURFACE, Color.TRANSPARENT, scale, 11))
	result.set_stylebox("focus", type, panel(Color.TRANSPARENT, FOCUS, scale))
	result.set_color("font_color", type, MUTED if quiet else TEXT)
	result.set_color("font_pressed_color", type, TEXT if primary else ACCENT)
	result.set_color("font_hover_color", type, TEXT)
	result.set_color("font_hover_pressed_color", type, TEXT if primary else ACCENT)
	result.set_color("font_focus_color", type, TEXT)
	result.set_color("font_disabled_color", type, DISABLED)


static func _scrollbars(result: Theme, scale: float) -> void:
	for type: String in ["HScrollBar", "VScrollBar"]:
		var rail := panel(Color.TRANSPARENT, Color.TRANSPARENT, scale)
		var edge := SIDE_TOP if type == "HScrollBar" else SIDE_LEFT
		rail.set_content_margin(edge, maxf(4.0, floorf(scale * 6.0)))
		result.set_stylebox("scroll", type, rail)
		result.set_stylebox("scroll_focus", type, rail)
		result.set_stylebox("grabber", type, panel(BORDER, Color.TRANSPARENT, scale))
		result.set_stylebox("grabber_highlight", type, panel(Color("#464959"), Color.TRANSPARENT, scale))
		result.set_stylebox("grabber_pressed", type, panel(Color("#64627a"), Color.TRANSPARENT, scale))


static func panel(fill: Color, edge := Color.TRANSPARENT, scale := 0.0, inset := 0) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	if edge.a > 0.0:
		style.set_border_width_all(maxi(1, roundi(scale)))
		style.border_color = edge
	style.set_corner_radius_all(roundi(6 * scale))
	var sides := roundi(inset * scale)
	style.content_margin_left = sides
	style.content_margin_right = sides
	style.content_margin_top = roundi((inset / 2.0) * scale)
	style.content_margin_bottom = style.content_margin_top
	return style


static func inset(control: MarginContainer, horizontal: int, vertical: int) -> void:
	control.add_theme_constant_override("margin_left", horizontal)
	control.add_theme_constant_override("margin_right", horizontal)
	control.add_theme_constant_override("margin_top", vertical)
	control.add_theme_constant_override("margin_bottom", vertical)
