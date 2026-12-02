@tool
class_name WeaponHitStopProfile
extends Resource
## Full-game hit-stop durations for one equipped weapon family.

@export_group("Light")
## Seconds the game freezes when a light attack damages an enemy that survives. Zero disables it.
@export_range(0.0, 0.5, 0.001, "suffix:s", "or_greater") var light_hit_seconds := 0.0
## Seconds the game freezes when a light attack lands the killing blow. Zero disables it.
@export_range(0.0, 0.5, 0.001, "suffix:s", "or_greater") var light_kill_seconds := 0.0

@export_group("Charged")
## Seconds the game freezes when a charged attack damages an enemy that survives. Zero disables it.
@export_range(0.0, 0.5, 0.001, "suffix:s", "or_greater") var charged_hit_seconds := 0.0
## Seconds the game freezes when a charged attack lands the killing blow. Zero disables it.
@export_range(0.0, 0.5, 0.001, "suffix:s", "or_greater") var charged_kill_seconds := 0.0

@export_group("Brutal Kill")
## Seconds the game freezes for a confirmed head burst or severance, with either attack weight. Enter -1 to inherit the ordinary kill duration or 0 to disable the stop.
@export_range(-1.0, 0.5, 0.001, "suffix:s", "or_greater") var brutal_kill_seconds := -1.0


func duration(heavy: bool, killed: bool, brutal := false) -> float:
	if killed and brutal and brutal_kill_seconds >= 0.0:
		return brutal_kill_seconds
	if heavy:
		return charged_kill_seconds if killed else charged_hit_seconds
	return light_kill_seconds if killed else light_hit_seconds


func validation_error() -> String:
	for seconds: float in [light_hit_seconds, light_kill_seconds, charged_hit_seconds, charged_kill_seconds]:
		if not is_finite(seconds) or seconds < 0.0:
			return "Hit stop durations must be finite and at least zero."
	if not is_finite(brutal_kill_seconds) or (brutal_kill_seconds < 0.0 and brutal_kill_seconds != -1.0):
		return "Brutal Kill hit stop must be -1 to inherit or a finite duration of at least zero."
	return ""
