@tool
class_name LethalImpactProfile
extends Resource
## Authored response to a lethal hit. The attack supplies its world-space contact and travel.

@export_group("Corpse Launch")
## Initial whole-body speed applied along the hit direction. Zero removes the added launch velocity.
@export_range(0.0, 20.0, 0.05, "suffix:m/s") var launch_speed := 1.25
## Apply the shared body-size resistance to whole-body launch speed.
@export var scale_launch_by_body_size := false
## Resolved damage past zero Life required to reach the maximum launch boost on a reference body.
@export_range(1.0, 150.0, 0.5) var launch_overkill_for_maximum := 28.0
## Additional fraction of launch speed at maximum overkill. A value of 0.5 adds 50 percent.
@export_range(0.0, 2.0, 0.01) var maximum_launch_bonus := 0.0
## Extra localized velocity on the struck ragdoll body. Independent of whole-body launch.
@export_range(0.0, 20.0, 0.05, "suffix:m/s") var contact_kick_speed := 1.25

@export_group("Blunt Overkill Launch")
## Forward distance traveled before the custom launch curve starts. Requires a launch velocity curve.
@export_range(0.0, 20.0, 0.05, "or_greater", "suffix:m") var launch_full_speed_distance := 1.0
## Time over which the curve reduces the forward launch velocity, starting after the full-speed distance.
@export_range(0.01, 5.0, 0.01, "or_greater", "suffix:s") var launch_decay_duration := 0.35
## Limits forward launch speed during the decay, as a fraction of initial speed. Applies to blunt weapon overkills with a corpse launch.
@export var launch_velocity_curve: Curve

@export_group("Brutal Kill")
## Allow a supported strike to confirm a Brutal Kill. Turning this off keeps the ordinary kill and its corpse impulse.
@export var brutal_kill_enabled := true
## Allow a lethal blunt strike with excess damage to burst a supported head at the hit point.
@export var head_burst_enabled := true
## Minimum resolved damage beyond zero Life needed for a blunt head burst. Exact kills never trigger it.
@export_range(0.0, 150.0, 0.5) var head_burst_minimum_overkill := 0.0

@export_group("Severance")
## Allow a lethal blade cut or an explicitly authored non-melee ability to detach limbs at contact.
@export var severance_enabled := false
## Maximum distance from a precise cut to a severable limb on a reference body.
@export_range(0.0, 0.50, 0.01, "suffix:m") var base_cut_radius := 0.27
## Additional resolved damage past zero Life required for each extra limb on a reference body.
@export_range(1.0, 100.0, 0.5) var overkill_per_limb := 10.0
## Maximum number of limbs a single lethal hit can detach.
@export_range(1, 5) var max_limbs := 3
## Additional reach along the strike direction at maximum severance overkill.
@export_range(0.0, 1.50, 0.01, "suffix:m") var maximum_cut_extension := 0.63
## Additional sideways tolerance at maximum severance overkill, before body resistance.
@export_range(0.0, 0.50, 0.01, "suffix:m") var maximum_cut_radius_bonus := 0.24
## Initial speed imparted to a detached limb against a reference body.
@export_range(0.0, 6.0, 0.05, "suffix:m/s") var limb_launch_speed := 1.20


func allows_head_burst(overkill: float) -> bool:
	return brutal_kill_enabled and head_burst_enabled and overkill > 0.0 and overkill >= head_burst_minimum_overkill


func allows_severance() -> bool:
	return brutal_kill_enabled and severance_enabled


func corpse_speed(overkill: float, resistance: float) -> float:
	var strength := clampf(overkill / launch_overkill_for_maximum, 0.0, 1.0)
	var scale := resistance if scale_launch_by_body_size else 1.0
	return launch_speed * (1.0 + strength * maximum_launch_bonus) / scale


func cut_count(overkill: float, resistance: float) -> int:
	var additional := floori(maxf(0.0, overkill) / (overkill_per_limb * resistance))
	return mini(max_limbs, 1 + additional)


func cut_extent(overkill: float, resistance: float) -> Vector2:
	var maximum := overkill_per_limb * resistance * float(maxi(1, max_limbs - 1))
	var strength := clampf(overkill / maximum, 0.0, 1.0)
	var radius := base_cut_radius / pow(resistance, 0.25) + strength * maximum_cut_radius_bonus
	return Vector2(radius, strength * maximum_cut_extension)


static func default_launch_curve() -> Curve:
	var curve := Curve.new()
	curve.add_point(Vector2(0.0, 1.0))
	curve.add_point(Vector2(1.0, 0.0))
	return curve


func launch_curve_error() -> String:
	if not is_finite(launch_full_speed_distance) or launch_full_speed_distance < 0.0:
		return "Full-speed launch distance must be finite and nonnegative."
	if not is_finite(launch_decay_duration) or launch_decay_duration <= 0.0:
		return "Launch decay duration must be finite and positive."
	var curve := launch_velocity_curve
	if curve == null:
		return ""
	if curve.point_count < 2 or not is_equal_approx(curve.min_domain, 0.0) \
			or not is_equal_approx(curve.max_domain, 1.0):
		return "Launch velocity needs a curve with at least two points and a 0–1 horizontal range."
	for index in curve.point_count:
		var point := curve.get_point_position(index)
		if not point.is_finite() or point.x < 0.0 or point.x > 1.0 or point.y < 0.0 or point.y > 1.0:
			return "Launch velocity curve points must be finite and between 0 and 1 on both axes."
		if not is_finite(curve.get_point_left_tangent(index)) or not is_finite(curve.get_point_right_tangent(index)):
			return "Launch velocity curve tangents must be finite."
	return ""


func validation_error() -> String:
	if not is_finite(launch_overkill_for_maximum) or launch_overkill_for_maximum <= 0.0 \
			or not is_finite(overkill_per_limb) or overkill_per_limb <= 0.0:
		return "Overkill thresholds must be finite and positive."
	if max_limbs < 1 or max_limbs > 5:
		return "A lethal hit can detach between one and five limbs."
	if not is_finite(head_burst_minimum_overkill) or head_burst_minimum_overkill < 0.0:
		return "Head burst overkill must be finite and nonnegative."
	for value: float in [launch_speed, maximum_launch_bonus, contact_kick_speed, base_cut_radius,
			maximum_cut_extension, maximum_cut_radius_bonus, limb_launch_speed]:
		if not is_finite(value) or value < 0.0:
			return "Launch speeds, cut tolerances, and bonuses must be finite and nonnegative."
	return launch_curve_error()
