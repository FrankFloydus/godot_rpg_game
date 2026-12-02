@tool
extends VBoxContainer
## Edits the lethal-hit response of one authored attack or its whole weight class.

const Fields := preload("res://addons/rpg_workbench/workbench_fields.gd")
const Form := preload("res://addons/rpg_workbench/workbench_resource_form.gd")
const HitShake := preload("res://data/presentation/weapon_hit_shake.gd")
const WeaponRoles := preload("res://shared/equipment/combat/weapon_roles.gd")
const AttackClips := preload("res://addons/rpg_workbench/workbench_hit_shake_preview.gd")
const SEVERANCE_FIELDS := ["severance_enabled", "base_cut_radius", "overkill_per_limb", "max_limbs",
	"maximum_cut_extension", "maximum_cut_radius_bonus", "limb_launch_speed"]
const HEAD_BURST_FIELDS := ["head_burst_enabled", "head_burst_minimum_overkill"]
const LAUNCH_CURVE_FIELDS := ["launch_full_speed_distance", "launch_decay_duration", "launch_velocity_curve"]

@onready var _attack: OptionButton = %Attack
@onready var _source: Label = %Source
@onready var _reset: Button = %Reset
@onready var _mount: VBoxContainer = %Form

var _family: String
var _feedback: Resource
var _changed: Callable
var _state: Dictionary[String, int]


func configure(scene: PackedScene, family: String, feedback: Resource, changed: Callable,
		state: Dictionary[String, int]) -> void:
	_family = family
	_feedback = feedback
	_changed = changed
	_state = state
	var help := "Select the default for this weapon's light or charged attacks, or select a specific swing."
	Fields.describe_control(%Label, "Attack", help)
	Fields.describe_control(_attack, "Attack", help)
	Fields.describe_control(_reset, "Reset to inherited",
		"Remove this selection's custom response and use the broader attack settings.")
	var clips := AttackClips.attack_choices(scene, family == "dagger_1h")
	for heavy: bool in [false, true]:
		_add_attack("Charged attacks · Default" if heavy else "Light attacks · Default", heavy, &"")
		for motion: StringName in clips:
			var charged := HitShake.is_charged_motion(motion) or motion.begins_with("paired_dagger_heavy_")
			if charged == heavy:
				_add_attack(clips[motion], heavy, motion)
	_attack.select(clampi(_state.get(_family, 0), 0, _attack.item_count - 1))
	_attack.item_selected.connect(_show_profile)
	_reset.pressed.connect(_reset_profile)
	_show_profile(_attack.selected)


func _add_attack(label: String, heavy: bool, motion: StringName) -> void:
	if _family == "staff":
		label = "Forked Staff Bolt" if heavy else "Staff Bolt"
		if not motion.is_empty():
			return
	_attack.add_item(label)
	_attack.set_item_metadata(_attack.item_count - 1, {"heavy": heavy, "motion": motion})


func _show_profile(index: int) -> void:
	_state[_family] = index
	var attack: Dictionary = _attack.get_item_metadata(index)
	var heavy: bool = attack.heavy
	var motion: StringName = attack.motion
	var own: Resource = _feedback.weapon_override(_family, heavy, motion)
	var profile: Resource = own if own != null else _feedback.weapon_profile(_family, heavy, motion).duplicate(true)
	for child: Node in _mount.get_children():
		_mount.remove_child(child)
		child.queue_free()
	var form := Form.new()
	_mount.add_child(form)
	var weapon_family := WeaponRoles.family(_family)
	var excluded := PackedStringArray()
	if weapon_family != WeaponRoles.EDGED:
		excluded.append_array(SEVERANCE_FIELDS)
	if weapon_family != WeaponRoles.BLUNT or _family == "unarmed":
		excluded.append_array(HEAD_BURST_FIELDS)
		excluded.append_array(LAUNCH_CURVE_FIELDS)
	form.build(profile, _write_profile.bind(heavy, motion, profile), Callable(), excluded)
	_show_inheritance(own != null, motion)


func _write_profile(heavy: bool, motion: StringName, profile: Resource) -> void:
	if _feedback.weapon_override(_family, heavy, motion) != profile:
		_feedback.set_weapon_override(_family, heavy, motion, profile)
	_show_inheritance(true, motion)
	_changed.call()


func _reset_profile() -> void:
	var attack: Dictionary = _attack.get_item_metadata(_attack.selected)
	_feedback.set_weapon_override(_family, attack.heavy, attack.motion, null)
	_show_profile(_attack.selected)
	_changed.call()


func _show_inheritance(own: bool, motion: StringName) -> void:
	_reset.disabled = not own
	if own:
		_source.text = "Custom response for this selection."
	else:
		_source.text = "Inherits the shared balance until edited." if motion.is_empty() else \
			"Inherits this weapon's attack default until edited."
