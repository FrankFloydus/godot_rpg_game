@tool
class_name AbilityDelivery
extends Resource
## Authoring settings for one delivery. The runtime profile keeps existing combat drivers compatible.

enum Kind {
	AUTO, MELEE_SWEEP, PROJECTILE, AREA, DASH, GUARD, GROUND_BARRAGE, COBWEB,
	COCOON, WEAPON_MELEE, WEAPON_STAFF, CUSTOM, THORNBACK_GUARD, TARGET_BEAM,
}

enum AreaShape { DISC, RING }

const GENERIC_SHAPES := {
	Kind.MELEE_SWEEP: "arc",
	Kind.PROJECTILE: "ray",
	Kind.DASH: "lane",
	Kind.GROUND_BARRAGE: "disc",
	Kind.TARGET_BEAM: "beam",
}

const RANGE_KINDS := [
	Kind.MELEE_SWEEP, Kind.PROJECTILE, Kind.AREA, Kind.DASH, Kind.GROUND_BARRAGE, Kind.COBWEB, Kind.TARGET_BEAM,
]
const WARNING_KINDS := [Kind.MELEE_SWEEP, Kind.PROJECTILE, Kind.AREA, Kind.DASH]
const ENEMY_ATTACK_KINDS := [
	Kind.MELEE_SWEEP, Kind.PROJECTILE, Kind.AREA, Kind.DASH, Kind.GROUND_BARRAGE, Kind.TARGET_BEAM,
]
const IMPACT_KINDS := [
	Kind.MELEE_SWEEP, Kind.PROJECTILE, Kind.AREA, Kind.DASH, Kind.GROUND_BARRAGE,
	Kind.WEAPON_MELEE, Kind.WEAPON_STAFF,
]

# Keep this table aligned with the combat driver's profile keys. Only the applicable fields
# override stored compatibility data. Negative numeric values leave an optional key unset.
const PROFILE_FIELDS := {
	&"start_range": &"start",
	&"reach": &"reach",
	&"half_angle": &"arc",
	&"width": &"width",
	&"forward_offset": &"offset",
	&"inner_radius": &"inner_radius",
	&"projectile_speed": &"speed",
	&"projectile_gravity": &"projectile_gravity",
	&"spread_degrees": &"spread",
	&"follow_up_seconds": &"second",
	&"dash_speed": &"dash_speed",
	&"attack_cost": &"attack_cost",
	&"strike_seconds": &"strike_seconds",
	&"guard_range": &"guard_range",
	&"guard_half_angle": &"guard_half_angle",
	&"guard_duration": &"duration",
	&"guard_first_delay": &"first_delay",
	&"cocoon_hatch_seconds": &"hatch_seconds",
	&"cocoon_health_fraction": &"health_fraction",
	&"meteor_count": &"meteor_count",
	&"meteor_interval": &"meteor_interval",
	&"impact_warning": &"impact_warning",
	&"beam_duration": &"beam_duration",
	&"beam_tick_interval": &"beam_tick_interval",
	&"beam_life_return_percent": &"beam_life_return_percent",
}

## Selects the delivery and which of its controls are available. Automatic reads older ability records.
@export var kind: Kind = Kind.AUTO:
	set(value):
		kind = value
		notify_property_list_changed()
		emit_changed()

@export_group("Targeting")
## Maximum distance at which enemy AI can start this move. Negative uses the fallback attack distance.
@export_range(-1.0, 100.0, 0.01, "or_greater", "suffix:m") var start_range := -1.0
## Maximum hit distance, projectile reach, or outer area radius. Negative uses the delivery's fallback.
@export_range(-1.0, 100.0, 0.01, "or_greater", "suffix:m") var reach := -1.0
## Displays a floor warning during windup for the current attack shape.
@export var floor_warning := false
## Shape of an area hit. A ring leaves its inner radius clear.
@export var area_shape: AreaShape = AreaShape.DISC:
	set(value):
		area_shape = value
		notify_property_list_changed()
		emit_changed()
## How far forward to place the center of the area hit. Negative uses the move's default.
@export_range(-1.0, 50.0, 0.01, "or_greater", "suffix:m") var forward_offset := -1.0
## Radius of the safe center of a ring. Negative uses the default safe center.
@export_range(-1.0, 50.0, 0.01, "or_greater", "suffix:m") var inner_radius := -1.0
## Angle the sweep covers on either side of the attack direction.
@export_range(-1.0, 180.0, 0.1, "suffix:°") var half_angle := -1.0
## Half-width of the dash's hit lane, measured from its center line.
@export_range(-1.0, 20.0, 0.01, "or_greater", "suffix:m") var width := -1.0
## How fast the caster moves while executing the dash.
@export_range(-1.0, 50.0, 0.01, "or_greater", "suffix:m/s") var dash_speed := -1.0

@export_group("Projectile")
## Reusable projectile asset, including its flight scene and presentation. Empty uses the standard projectile.
@export var projectile: AbilityProjectile
## Flight speed before the caster's projectile modifiers are applied.
@export_range(-1.0, 60.0, 0.01, "or_greater", "suffix:m/s") var projectile_speed := -1.0
## Downward acceleration during flight in meters per second squared. Zero gives a straight path.
@export_range(0.0, 60.0, 0.01, "or_greater", "suffix:m/s²") var projectile_gravity := 0.0
## Additional projectile angle on either side of aim. Negative disables the extra side shots.
@export_range(-1.0, 180.0, 0.1, "suffix:°") var spread_degrees := -1.0
## Delay before a second projectile. Negative keeps the move to one volley.
@export_range(-1.0, 10.0, 0.01, "or_greater", "suffix:s") var follow_up_seconds := -1.0

@export_group("Ground Barrage")
## Number of separate impacts this channel schedules.
@export_range(1, 50, 1, "or_greater") var meteor_count := 10
## Seconds between meteor impact marks.
@export_range(0.10, 10.0, 0.01, "or_greater", "suffix:s") var meteor_interval := 1.0
## Seconds from marking the impact to the meteor landing. Cannot exceed the interval.
@export_range(0.05, 10.0, 0.01, "or_greater", "suffix:s") var impact_warning := 0.78
## Marks the target's latest position for each impact. Off reuses the first impact position.
@export var sample_target_each_impact := true

@export_group("Barrage Scenes")
## Controller scene for the repeated ground impacts and their cast lifetime.
@export var barrage_scene: PackedScene
## Warning scene centered and scaled to this impact. Empty uses the standard warning circle.
@export var warning_scene: PackedScene
## Optional replacement for the falling meteor's art.
@export var meteor_scene: PackedScene
## Optional replacement for the visual played when a meteor lands.
@export var impact_scene: PackedScene

@export_group("Target Beam")
## Maximum time the beam remains active after the windup. Broken line of sight ends it immediately.
@export_range(0.10, 30.0, 0.01, "or_greater", "suffix:s") var beam_duration := 6.0
## Delay between damage ticks. The first tick occurs after this delay. Base attack damage multiplied
## by the ability's Damage Multiplier sets damage per second before mitigation.
@export_range(0.10, 10.0, 0.01, "suffix:s") var beam_tick_interval := 1.0
## Percentage of Life actually lost to the beam restored to its caster. Ward absorption grants no healing.
@export_range(0.0, 100.0, 1.0, "suffix:%") var beam_life_return_percent := 0.0
## Optional continuous visual driven from the caster socket to the target. Inherit from Target Beam Visual.
@export var beam_scene: PackedScene

@export_group("Channeling")
## Keeps turning toward the target while the sustained cast is active.
@export var track_target_during_channel := true

@export_group("Guard")
## Distance at which a shield user considers entering guard.
@export_range(-1.0, 10.0, 0.01, "or_greater", "suffix:m") var guard_range := -1.0
## Direction covered on either side of the shield's facing.
@export_range(-1.0, 90.0, 0.1, "suffix:°") var guard_half_angle := -1.0
## Time a Thornback's guard stays active after it rises.
@export_range(-1.0, 20.0, 0.01, "or_greater", "suffix:s") var guard_duration := -1.0
## Delay before the Thornback can first enter guard in an encounter.
@export_range(-1.0, 20.0, 0.01, "or_greater", "suffix:s") var guard_first_delay := -1.0

@export_group("Cocoon")
## Time the creature spends in its cocoon before hatching.
@export_range(-1.0, 30.0, 0.01, "or_greater", "suffix:s") var cocoon_hatch_seconds := -1.0
## Fraction of maximum Life used by the cocoon's breakable shell.
@export_range(-1.0, 1.0, 0.01) var cocoon_health_fraction := -1.0

@export_group("Combat Timing")
## Encounter attack budget multiplier for this move. Negative uses the normal budget cost.
@export_range(-1.0, 10.0, 0.01, "or_greater", "suffix:×") var attack_cost := -1.0
## Duration of an authored enemy strike clip. Negative follows the usual motion timing.
@export_range(-1.0, 10.0, 0.01, "or_greater", "suffix:s") var strike_seconds := -1.0

@export_group("On Impact")
## Additional actions to resolve in order at the delivery's impact point.
@export var on_impact: Array[AbilityImpactAction] = []


func has_custom_execution() -> bool:
	return false


func execute_custom(_caster: Node3D, _target: Node3D, _profile: Dictionary, _details: Dictionary) -> void:
	pass


func _validate_property(property: Dictionary) -> void:
	var field := StringName(property["name"])
	if (PROFILE_FIELDS.has(field) or field in [
		&"area_shape", &"floor_warning", &"projectile", &"on_impact", &"barrage_scene",
		&"warning_scene", &"meteor_scene", &"impact_scene", &"sample_target_each_impact",
		&"track_target_during_channel", &"beam_scene",
	]) and not _uses_field(field):
		property["usage"] &= ~PROPERTY_USAGE_EDITOR


func _uses_field(field: StringName) -> bool:
	match field:
		&"start_range", &"reach":
			return kind in RANGE_KINDS or kind == Kind.CUSTOM and has_custom_execution()
		&"floor_warning":
			return kind in WARNING_KINDS
		&"area_shape", &"forward_offset":
			return kind == Kind.AREA
		&"inner_radius":
			return kind == Kind.AREA and area_shape == AreaShape.RING
		&"half_angle":
			return kind == Kind.MELEE_SWEEP
		&"width", &"dash_speed":
			return kind == Kind.DASH
		&"projectile", &"projectile_gravity", &"spread_degrees", &"follow_up_seconds":
			return kind == Kind.PROJECTILE
		&"on_impact":
			return kind in IMPACT_KINDS
		&"projectile_speed":
			return kind in [Kind.PROJECTILE, Kind.COBWEB]
		&"barrage_scene", &"warning_scene", &"meteor_scene", &"impact_scene", &"meteor_count", \
				&"meteor_interval", &"impact_warning", &"sample_target_each_impact":
			return kind == Kind.GROUND_BARRAGE
		&"track_target_during_channel":
			return kind in [Kind.GROUND_BARRAGE, Kind.TARGET_BEAM]
		&"beam_duration", &"beam_tick_interval", &"beam_life_return_percent", &"beam_scene":
			return kind == Kind.TARGET_BEAM
		&"guard_range", &"guard_half_angle":
			return kind == Kind.GUARD
		&"guard_duration", &"guard_first_delay":
			return kind == Kind.THORNBACK_GUARD
		&"cocoon_hatch_seconds", &"cocoon_health_fraction":
			return kind == Kind.COCOON
		&"attack_cost", &"strike_seconds":
			return kind in ENEMY_ATTACK_KINDS or kind == Kind.CUSTOM and has_custom_execution()
	return false


func profile_keys() -> PackedStringArray:
	var keys := PackedStringArray()
	if kind in GENERIC_SHAPES or kind == Kind.AREA:
		keys.append("shape")
	if _uses_field(&"floor_warning"):
		keys.append("floor_warning")
	for field: StringName in PROFILE_FIELDS:
		if _uses_field(field):
			keys.append(String(PROFILE_FIELDS[field]))
	return keys


static func from_profile(delivery_kind: Kind, profile: Dictionary) -> AbilityDelivery:
	var result := AbilityDelivery.new()
	result.kind = delivery_kind
	if delivery_kind == Kind.AREA and profile.get("shape", "") == "ring":
		result.area_shape = AreaShape.RING
	result.floor_warning = profile.get("floor_warning", "") == "always"
	for field: StringName in PROFILE_FIELDS:
		var key := String(PROFILE_FIELDS[field])
		if result._uses_field(field) and profile.has(key):
			result.set(field, profile[key])
	return result


func apply_to_profile(profile: Dictionary) -> void:
	if kind == Kind.AREA:
		profile["shape"] = "ring" if area_shape == AreaShape.RING else "disc"
	elif kind in GENERIC_SHAPES:
		profile["shape"] = GENERIC_SHAPES[kind]
	if _uses_field(&"floor_warning"):
		if floor_warning:
			profile["floor_warning"] = "always"
		else:
			profile.erase("floor_warning")
	for field: StringName in PROFILE_FIELDS:
		if not _uses_field(field):
			continue
		var key := String(PROFILE_FIELDS[field])
		var value: Variant = get(field)
		if value >= 0:
			profile[key] = value
		else:
			profile.erase(key)


func validation_error() -> String:
	for field: StringName in PROFILE_FIELDS:
		if _uses_field(field) and not is_finite(float(get(field))):
			return "Delivery values must be finite."
	if _uses_field(&"start_range") and (start_range < 0.0 or reach <= 0.0):
		return "Set a nonnegative start range and a positive reach for this delivery."
	if kind in [Kind.PROJECTILE, Kind.COBWEB] and projectile_speed <= 0.0:
		return "A projectile needs a positive flight speed."
	if kind == Kind.DASH and width <= 0.0:
		return "A dash needs a positive lane half-width."
	if kind == Kind.GUARD and (guard_range <= 0.0 or guard_half_angle < 0.0 or guard_half_angle > 90.0):
		return "Set a positive guard range and a half-angle between 0 and 90 degrees."
	if kind == Kind.PROJECTILE:
		if projectile_gravity < 0.0:
			return "Projectile gravity must be nonnegative."
		if projectile != null:
			var error: String = projectile.validation_error()
			if not error.is_empty():
				return error
	if kind in IMPACT_KINDS:
		for action: AbilityImpactAction in on_impact:
			if action == null:
				return "Assign a record to every impact action."
			var error: String = action.validation_error()
			if not error.is_empty():
				return error
	if kind == Kind.GROUND_BARRAGE:
		if meteor_count < 1:
			return "A barrage must contain at least one impact."
		if meteor_interval < 0.10:
			return "A barrage requires at least 0.10 seconds between impact marks."
		if impact_warning < 0.05 or (impact_warning > meteor_interval and not is_equal_approx(impact_warning, meteor_interval)):
			return "Impact warning must be at least 0.05 seconds and no longer than the meteor interval."
		if barrage_scene != null and not _uses_barrage_controller(barrage_scene):
			return "The barrage scene must use the Ground Barrage controller."
		for visual: PackedScene in [warning_scene, meteor_scene, impact_scene]:
			if visual != null and not _has_spatial_root(visual):
				return "Barrage warning, meteor, and impact scenes each need a Node3D root."
	if kind == Kind.TARGET_BEAM:
		if start_range > reach:
			return "Beam start range cannot exceed its maintained reach."
		if beam_tick_interval < 0.10 or (beam_tick_interval > beam_duration and not is_equal_approx(beam_tick_interval, beam_duration)):
			return "Set a beam tick interval of at least 0.10 seconds and no longer than its duration."
		if beam_life_return_percent < 0.0 or beam_life_return_percent > 100.0:
			return "Beam Life return must be between 0 and 100 percent."
		if beam_scene != null and not _uses_controller(beam_scene, "res://shared/combat/effects/target_beam_visual.gd"):
			return "The target beam scene must use the Target Beam Visual controller."
	if kind == Kind.AREA and area_shape == AreaShape.RING and reach >= 0 and inner_radius >= reach:
		return "The inner radius must be smaller than the outer radius."
	return ""


static func _has_spatial_root(scene: PackedScene) -> bool:
	var state := scene.get_state()
	while state != null and state.get_node_count() > 0:
		var type := state.get_node_type(0)
		if not type.is_empty():
			return type == &"Node3D" or ClassDB.is_parent_class(type, &"Node3D")
		state = state.get_base_scene_state()
	return false


static func _uses_barrage_controller(scene: PackedScene) -> bool:
	return _uses_controller(scene, "res://script/combat/ground_barrage.gd", &"GroundBarrage")


static func _uses_controller(scene: PackedScene, script_path: String, alias: StringName = &"") -> bool:
	var state := scene.get_state()
	while state != null and state.get_node_count() > 0:
		for index: int in state.get_node_property_count(0):
			if state.get_node_property_name(0, index) != &"script":
				continue
			var script := state.get_node_property_value(0, index) as Script
			while script != null:
				if script.resource_path == script_path or (not alias.is_empty() and script.get_global_name() == alias):
					return true
				script = script.get_base_script()
			return false
		state = state.get_base_scene_state()
	return false
