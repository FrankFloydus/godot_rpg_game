extends RefCounted
## Keeps scripted SceneTree runs free of desktop cursor capture.

static var _requested_mode := Input.MOUSE_MODE_VISIBLE
static var _scripted_run := "--script" in OS.get_cmdline_args() or "-s" in OS.get_cmdline_args() \
	or "--test-no-mouse-capture" in OS.get_cmdline_user_args()


static func set_gameplay_aim(enabled: bool) -> void:
	set_mode(Input.MOUSE_MODE_CAPTURED if enabled else Input.MOUSE_MODE_VISIBLE)


static func gameplay_aim_enabled() -> bool:
	return mode() == Input.MOUSE_MODE_CAPTURED


static func set_mode(requested: Input.MouseMode) -> void:
	_requested_mode = requested
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if _scripted_run else requested


static func mode() -> Input.MouseMode:
	return _requested_mode if _scripted_run else Input.mouse_mode
