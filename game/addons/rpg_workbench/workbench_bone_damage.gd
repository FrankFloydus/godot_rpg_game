@tool
extends VBoxContainer

signal bone_selected(bone: StringName)

const BoneDamage := preload("res://shared/combat/enemies/enemy_bone_damage.gd")
const Profile := preload("res://data/combat/enemy_bone_damage_profile.gd")
const Fields := preload("res://addons/rpg_workbench/workbench_fields.gd")
const Preview := preload("res://addons/rpg_workbench/workbench_bone_damage_preview.gd")

@onready var _preview: Preview = %Preview
@onready var _selector: OptionButton = %BoneSelector
@onready var _light: SpinBox = %Light
@onready var _heavy: SpinBox = %Heavy

var _profile: Profile
var _bone_indices: Dictionary[StringName, int] = {}
var _selected_bone := &""


func _ready() -> void:
	_preview.bone_selected.connect(select_bone)
	_selector.item_selected.connect(_choose_from_list)
	_light.value_changed.connect(_write_multiplier.bind(false))
	_heavy.value_changed.connect(_write_multiplier.bind(true))


func configure(scene: PackedScene, profile: Profile, preferred := &"") -> void:
	_profile = profile
	var actor := scene.instantiate()
	var skeleton := BoneDamage.main_skeleton(actor.get_node_or_null(^"Model") as Node3D) if actor != null else null
	var has_skeleton := skeleton != null
	var bones: PackedStringArray = []
	var first_head := &""
	var spine_count := 0
	if has_skeleton:
		for index in skeleton.get_bone_count():
			var bone := skeleton.get_bone_name(index)
			var region := Profile.bone_region(bone)
			if region.is_empty():
				continue
			if region == &"head" and first_head.is_empty():
				first_head = bone
			if region == &"spine":
				spine_count += 1
			bones.append(String(bone))
			_add_option(bone, region, spine_count)
	if actor != null:
		actor.free()
	if bones.is_empty():
		%EditorBody.hide()
		%Empty.text = "This creature has no eligible bones on the main rig." if has_skeleton else \
			"This creature has no main skeleton under Model."
		%Empty.show()
		return
	_preview.configure(scene, bones)
	var first := first_head if not first_head.is_empty() else StringName(bones[0])
	select_bone(preferred if _bone_indices.has(preferred) else first)


func fit_preview(scroll: ScrollContainer) -> void:
	_preview.custom_minimum_size.y = clampf(scroll.size.y - 6.0, 275.0, 440.0)


func selected_bone() -> StringName:
	return _selected_bone


func select_bone(bone: StringName) -> void:
	if not _bone_indices.has(bone):
		return
	_selected_bone = bone
	_selector.select(_bone_indices[bone])
	%RigName.text = String(bone)
	%RigName.tooltip_text = "Exact rig bone name · %s" % bone
	_update_field(_light, %LightLabel, false)
	_update_field(_heavy, %HeavyLabel, true)
	_preview.select_bone(bone)
	bone_selected.emit(bone)


func _add_option(bone: StringName, region: StringName, spine_index: int) -> void:
	var title := String(region).capitalize()
	var side := Profile.bone_side(bone)
	if region == &"spine":
		title = "%s %d" % [title, spine_index]
	elif not side.is_empty():
		title = "%s %s" % [String(side).capitalize(), title.to_lower()]
	var index := _selector.item_count
	_selector.add_item(title)
	_selector.set_item_metadata(index, bone)
	_selector.get_popup().set_item_tooltip(index, String(bone))
	_bone_indices[bone] = index


func _choose_from_list(index: int) -> void:
	select_bone(_selector.get_item_metadata(index))


func _update_field(spin: SpinBox, label: Label, heavy: bool) -> void:
	var weight := "heavy" if heavy else "light"
	var title := "%s attack damage · %s" % [weight.capitalize(), _selected_bone]
	var help := "Multiplier on a player %s melee hit to %s. 1× is normal damage, 4× quadruples damage, and 0× prevents damage." \
		% [weight, _selected_bone]
	spin.set_value_no_signal(_profile.multiplier(_selected_bone, heavy))
	for control: Control in [label, spin, spin.get_line_edit()]:
		Fields.describe_control(control, title, help)


func _write_multiplier(value: float, heavy: bool) -> void:
	if not _selected_bone.is_empty():
		_profile.set_multiplier(_selected_bone, heavy, value)
