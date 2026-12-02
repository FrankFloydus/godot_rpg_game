@tool
extends EditorInspectorPlugin

const Help := preload("res://addons/rpg_workbench/workbench_property_help.gd")
const Catalog := preload("res://addons/rpg_workbench/workbench_catalog.gd")
const Schema := preload("res://addons/rpg_workbench/workbench_ability_schema.gd")
const Property := preload("res://addons/rpg_workbench/workbench_property.gd")
const AssetProperty := preload("res://addons/rpg_workbench/workbench_asset_property.gd")
const EffectList := preload("res://addons/rpg_workbench/workbench_effect_list.gd")
const CurveProperty := preload("res://addons/rpg_workbench/workbench_curve_property.gd")
const WeaponSway := preload("res://data/equipment/weapon_sway_settings.gd")

const CURVE_PROFILE_SCRIPTS := [
	"res://data/presentation/combat_feedback.gd",
	"res://data/combat/enemy_scaling.gd",
	"res://data/equipment/weapon_bob_style.gd",
	"res://data/equipment/weapon_gait_motion.gd",
	"res://data/equipment/weapon_air_motion.gd",
]

var open_effect: Callable
var open_bob_style: Callable


func _can_handle(object: Object) -> bool:
	if object is AbilityDefinition or object is EffectDefinition or object is WeaponSway:
		return true
	var script := object.get_script() as Script
	return script != null and script.resource_path in CURVE_PROFILE_SCRIPTS


func _parse_property(object: Object, type: Variant.Type, name: String, _hint_type: PropertyHint,
		hint_string: String, _usage_flags: int, _wide: bool) -> bool:
	if type == TYPE_OBJECT and hint_string == "Curve" and Help.CURVE_PROPERTIES.has(name):
		var details: Array = Help.CURVE_PROPERTIES[name]
		var editor := CurveProperty.new()
		editor.configure(details[0], details[1], details[2])
		add_property_editor(name, editor)
		return true
	if object is WeaponSway:
		return _parse_weapon_sway(object, name)
	if not (object is AbilityDefinition or object is EffectDefinition):
		return false
	match name:
		"id":
			return true
		"execution_profile":
			var editor := Property.new()
			var fixed := Schema.FIXED_FOOTPRINTS.has(object.id) or Schema.FIXED_FOOTPRINTS.has(object.action_key)
			editor.configure_profile(fixed, Schema.is_gravefall(object))
			add_property_editor(name, editor, false, "Hit shape and targeting")
			return true
		"action_key":
			# The stored value only adapts older ability assets to the typed delivery model.
			return true
		"damage_type":
			_add_choice(name, "Damage type", Schema.DAMAGE_TYPES,
				"Damage element resolved by this hit or periodic effect. Default uses the owning ability or caster's rules.")
			return true
		"icon_key":
			_add_choice(name, "Fallback icon", Schema.ICONS,
				"The built-in icon used when no texture is assigned above.")
			return true
		"on_hit_effects":
			var editor := EffectList.new()
			editor.configure(_effect_choices(), open_effect)
			add_property_editor(name, editor, false, "Effects on confirmed hits")
			return true
	if Help.PRESENTATION.has(name):
		var definition: Array = Help.PRESENTATION[name]
		var editor := AssetProperty.new()
		editor.configure(definition[0], definition[2])
		add_property_editor(name, editor, false, definition[1])
		return true
	return false


func _parse_weapon_sway(object: Resource, name: String) -> bool:
	if name != "bob_style" or object.bob_style == null or object.bob_style.is_built_in():
		return false
	var editor := AssetProperty.new()
	editor.configure("WeaponBobStyle", "Shared movement and bob settings assigned to this profile.", open_bob_style)
	add_property_editor(name, editor, false, "Bob style")
	return true


func _add_choice(property: String, label: String, choices: Dictionary, help: String) -> void:
	var editor := Property.new()
	editor.configure_choice(choices, help)
	add_property_editor(property, editor, false, label)


func _effect_choices() -> Array[EffectDefinition]:
	var choices: Array[EffectDefinition] = []
	for path: String in Catalog.effect_paths():
		var candidate := ResourceLoader.load(path) as EffectDefinition
		if candidate != null:
			choices.append(candidate)
	choices.sort_custom(func(first: EffectDefinition, second: EffectDefinition) -> bool:
		return first.display_name.nocasecmp_to(second.display_name) < 0)
	return choices
