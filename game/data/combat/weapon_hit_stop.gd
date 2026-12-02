@tool
extends Resource
## Saved hit-stop overrides keyed by the family of the weapon that made contact.

@export_storage var profiles: Dictionary[String, WeaponHitStopProfile] = {}

var _saved_digest := ""
var _last_refresh_frame := -1


## The Workbench and an editor-launched game have separate resource caches.
func refresh_saved_profiles() -> void:
	if not OS.has_feature("editor") or resource_path.is_empty():
		return
	var frame := Engine.get_physics_frames()
	if _last_refresh_frame == frame:
		return
	_last_refresh_frame = frame
	var digest := FileAccess.get_sha256(resource_path)
	if digest.is_empty() or digest == _saved_digest:
		return
	var refreshed := ResourceLoader.load(resource_path, "", ResourceLoader.CACHE_MODE_IGNORE)
	if refreshed != null and refreshed.get_script() == get_script() and refreshed.validation_error().is_empty():
		profiles = refreshed.profiles
		_saved_digest = digest
		emit_changed()


func profile(family: String) -> WeaponHitStopProfile:
	return profiles.get(family)


func set_profile(family: String, values: WeaponHitStopProfile) -> void:
	profiles[family] = values
	emit_changed()


func duration(family: String, heavy: bool, killed: bool, brutal := false) -> float:
	var values := profile(family)
	return values.duration(heavy, killed, brutal) if values != null else 0.0


func validation_error() -> String:
	for family: String in profiles:
		var values := profile(family)
		if family.is_empty() or values == null:
			return "Hit stop needs a weapon family and its profile."
		var error := values.validation_error()
		if not error.is_empty():
			return "%s. %s" % [family.capitalize(), error]
	return ""
