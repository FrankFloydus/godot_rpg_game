@tool
class_name AbilityProjectile
extends Resource
## A reusable projectile scene and flight appearance. The ability's delivery owns gameplay travel values.

enum Appearance { DAMAGE_TYPE, ARROW, BOLT, SHELL_SHARD, SILK_NEEDLE }
const FLIGHT_SCRIPT := "res://shared/combat/effects/enemy_projectile.gd"

## Name shown in asset pickers. Give shared projectile variants recognizable names.
@export var display_name := ""
## Pooled flight scene. Its root uses the Enemy Projectile flight script. Leave empty to use the standard flight scene.
@export var scene: PackedScene
## Selects an authored appearance inside the flight scene. Damage Type chooses the arrow for physical damage and the bolt for magic damage.
@export var appearance: Appearance = Appearance.DAMAGE_TYPE
## Optional Node3D scene displayed in flight in place of the standard mesh and particles.
@export var flight_visual: PackedScene
## Default attached flight sound or visual. The ability's Flight cue can replace or suppress either channel.
@export var flight_cue: AbilityCue
## Apply the color below in place of the color supplied by the casting actor.
@export var override_tint := false
## Tint of the standard magical bolt's core and trailing particles when Override Tint is enabled.
@export var tint := Color.WHITE


func validation_error() -> String:
	if scene != null and not _has_flight_script(scene):
		return "The projectile scene's root must use the Enemy Projectile flight script."
	if flight_visual != null and not _has_3d_root(flight_visual):
		return "The flight visual must be a scene with a Node3D root."
	if flight_cue != null:
		if flight_cue.sound_mode == AbilityCue.Mode.OVERRIDE and flight_cue.sound == null:
			return "Assign a sound to the projectile's flight sound override."
		if flight_cue.visual_mode == AbilityCue.Mode.OVERRIDE \
				and (flight_cue.visual == null or not _has_3d_root(flight_cue.visual)):
			return "Assign a Node3D scene to the projectile's flight visual override."
	return ""


static func _has_flight_script(packed: PackedScene) -> bool:
	var state := packed.get_state()
	while state != null and state.get_node_count() > 0:
		for property in state.get_node_property_count(0):
			if state.get_node_property_name(0, property) != &"script":
				continue
			var script := state.get_node_property_value(0, property) as Script
			while script != null:
				if script.resource_path == FLIGHT_SCRIPT:
					return true
				script = script.get_base_script()
			return false
		state = state.get_base_scene_state()
	return false


static func _has_3d_root(packed: PackedScene) -> bool:
	var state := packed.get_state()
	while state != null and state.get_node_count() > 0:
		var native_type := state.get_node_type(0)
		if not native_type.is_empty():
			return native_type == &"Node3D" or ClassDB.is_parent_class(native_type, &"Node3D")
		state = state.get_base_scene_state()
	return false
