extends RefCounted

const PREFERENCES_PATH := "user://settings.cfg"
const DISPLAY := "display"
const FULLSCREEN_KEY := "fullscreen"
const GENERAL := "general"
const PAUSE_ON_FOCUS_LOSS_KEY := "pause_on_focus_loss"
const COMBAT := "combat"
const DIRECTIONAL_CHARGE_KEY := "directional_charge"
const TOGGLE_KEYS := {DISPLAY: FULLSCREEN_KEY, GENERAL: PAUSE_ON_FOCUS_LOSS_KEY, COMBAT: DIRECTIONAL_CHARGE_KEY}


static func load_fullscreen(path: String, fallback: bool) -> bool:
	return _load_toggle(path, DISPLAY, FULLSCREEN_KEY, fallback)


static func save_fullscreen(path: String, enabled: bool) -> Error:
	return _save_toggle(path, DISPLAY, FULLSCREEN_KEY, enabled)


static func load_pause_on_focus_loss(path: String) -> bool:
	return _load_toggle(path, GENERAL, PAUSE_ON_FOCUS_LOSS_KEY, false)


static func save_pause_on_focus_loss(path: String, enabled: bool) -> Error:
	return _save_toggle(path, GENERAL, PAUSE_ON_FOCUS_LOSS_KEY, enabled)


static func load_directional_charge(path: String, fallback := false) -> bool:
	return _load_toggle(path, COMBAT, DIRECTIONAL_CHARGE_KEY, fallback)


static func save_directional_charge(path: String, enabled: bool) -> Error:
	return _save_toggle(path, COMBAT, DIRECTIONAL_CHARGE_KEY, enabled)


static func _load_toggle(path: String, section: String, key: String, fallback: bool) -> bool:
	var value: Variant = _read_toggle(_read_config(path), section, key)
	if value is not bool:
		value = _read_toggle(_read_config(path + ".bak"), section, key)
	return value if value is bool else fallback


static func _save_toggle(path: String, section: String, key: String, enabled: bool) -> Error:
	if path.is_empty():
		return ERR_INVALID_PARAMETER
	var final_path := ProjectSettings.globalize_path(path)
	var directory_error := DirAccess.make_dir_recursive_absolute(final_path.get_base_dir())
	if directory_error != OK:
		return directory_error
	var staging_path := "%s.%d.%d.tmp" % [final_path, OS.get_process_id(), Time.get_ticks_usec()]
	var config := _read_config(final_path)
	var backup := _read_config(final_path + ".bak")
	var back_up_current := config != null
	if config == null:
		config = backup if backup != null else ConfigFile.new()
	elif backup != null:
		for recovery_section: String in TOGGLE_KEYS:
			var recovery_key: String = TOGGLE_KEYS[recovery_section]
			var recovered: Variant = _read_toggle(backup, recovery_section, recovery_key)
			if recovered is bool and _read_toggle(config, recovery_section, recovery_key) is not bool:
				config.set_value(recovery_section, recovery_key, recovered)
				back_up_current = false
	config.set_value(section, key, enabled)
	var file := FileAccess.open(staging_path, FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	var written := file.store_string(config.encode_to_text())
	file.flush()
	var result := file.get_error()
	file.close()
	if result == OK and (not written or _read_toggle(_read_config(staging_path), section, key) != enabled):
		result = ERR_FILE_CANT_WRITE
	# Keep an existing recovery file when the current file depended on it.
	if result == OK and back_up_current:
		result = DirAccess.rename_absolute(final_path, final_path + ".bak")
	if result == OK:
		result = DirAccess.rename_absolute(staging_path, final_path)
	if result != OK:
		DirAccess.remove_absolute(staging_path)
	return result


static func _read_config(path: String) -> ConfigFile:
	var config := ConfigFile.new()
	return config if config.load(path) == OK else null


static func _read_toggle(config: ConfigFile, section: String, key: String) -> Variant:
	if config == null or not config.has_section_key(section, key):
		return null
	return config.get_value(section, key)
