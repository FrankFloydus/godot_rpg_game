@tool
class_name EnemyBoneDamageProfile
extends Resource
## Per-creature melee damage overrides keyed by exact main-rig anatomical bone name.

const REGION_BY_NAME := {
	"head": &"head", "skull": &"head",
	"spine": &"spine", "chest": &"spine", "upperchest": &"spine",
	"forearm": &"forearm", "forearmstretch": &"forearm", "lowerarm": &"forearm",
	"hand": &"hand",
	"thigh": &"thigh", "thighstretch": &"thigh", "upperleg": &"thigh", "upleg": &"thigh",
	"leg": &"calf", "legstretch": &"calf", "calf": &"calf", "shin": &"calf", "lowerleg": &"calf",
	"foot": &"foot",
}

@export_storage var light: Dictionary[StringName, float] = {}
@export_storage var heavy: Dictionary[StringName, float] = {}


static func source_for_scene(scene_path: String) -> String:
	return scene_path.get_basename() + "_bone_damage.tres" if not scene_path.is_empty() else ""


static func bone_region(bone: StringName) -> StringName:
	return REGION_BY_NAME.get(_bone_parts(bone)[0], &"")


static func bone_side(bone: StringName) -> StringName:
	var parts := _bone_parts(bone)
	return StringName(parts[1]) if REGION_BY_NAME.has(parts[0]) else &""


static func _bone_parts(bone: StringName) -> PackedStringArray:
	var name := String(bone).strip_edges().to_lower()
	name = name.get_slice(":", name.get_slice_count(":") - 1)
	name = name.replace(".", "_").replace("-", "_").replace(" ", "_")
	name = name.trim_prefix("bip001_").trim_prefix("bip01_")
	var side := ""
	for direction: String in ["left", "right"]:
		var initial := direction.left(1)
		if name.begins_with(direction) or name.ends_with(direction):
			name = name.trim_prefix(direction).trim_suffix(direction)
			side = direction
			break
		if name.begins_with(initial + "_") or name.ends_with("_" + initial):
			name = name.trim_prefix(initial + "_").trim_suffix("_" + initial)
			side = direction
			break
	name = name.trim_suffix("_x").replace("_", "")
	if name.begins_with("spine"):
		name = name.rstrip("0123456789")
	return PackedStringArray([name, side])


func multiplier(bone: StringName, is_heavy: bool) -> float:
	var values := heavy if is_heavy else light
	var value: float = values.get(bone, 1.0)
	if value == 1.0 or not is_finite(value) or value < 0.0 or bone_region(bone).is_empty():
		return 1.0
	return value


func has_overrides(is_heavy: bool) -> bool:
	var values := heavy if is_heavy else light
	for bone: StringName in values:
		if multiplier(bone, is_heavy) != 1.0:
			return true
	return false


func set_multiplier(bone: StringName, is_heavy: bool, value: float) -> void:
	if not is_finite(value) or value < 0.0 or bone_region(bone).is_empty() or value == multiplier(bone, is_heavy):
		return
	var values := heavy if is_heavy else light
	if value == 1.0:
		values.erase(bone)
	else:
		values[bone] = value
	emit_changed()


func validation_error() -> String:
	for values in [light, heavy]:
		for bone: StringName in values:
			if bone.is_empty() or not is_finite(values[bone]) or values[bone] < 0.0:
				return "Bone damage requires a bone name and a finite, non-negative multiplier."
	return ""
