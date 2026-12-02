extends Node
## Hosts the game's player in the standalone layout test without loading a campaign.

const PLAYER_SCENE := preload("res://scenes/player/player.tscn")
const Player := preload("res://scenes/player/player.gd")
const MOVEMENT_KEYS := {
	&"forward": KEY_W, &"back": KEY_S, &"left": KEY_A, &"right": KEY_D,
	&"sprint": KEY_SHIFT, &"jump": KEY_SPACE,
}


static func spawn(target: Node3D, spawn_transform: Transform3D) -> Node3D:
	# The campaign normally registers these actions. Keep any bindings already installed.
	for action: StringName in MOVEMENT_KEYS:
		if not InputMap.has_action(action):
			InputMap.add_action(action)
		if InputMap.action_get_events(action).is_empty():
			var event := InputEventKey.new()
			event.physical_keycode = MOVEMENT_KEYS[action]
			InputMap.action_add_event(action, event)

	var player := PLAYER_SCENE.instantiate() as Player
	player.transform = target.global_transform.affine_inverse() * spawn_transform
	target.add_child(player)
	var weapon_view := player.get_node("Neck/Camera3D/WeaponView") as Node3D
	weapon_view.hide()
	var lamp := player.get_node("Neck/Camera3D/PlayerLamp") as OmniLight3D
	lamp.light_color = Color(0.76, 0.74, 0.70)
	lamp.light_energy = 0.23
	lamp.omni_range = 3.8
	lamp.omni_attenuation = 1.55
	player.camera.make_current()

	var controls := MouseCapture.new()
	controls.player = player
	player.add_child(controls)
	return player


class MouseCapture extends Node:
	var player: Player
	var _previous_mode: Input.MouseMode

	func _ready() -> void:
		_previous_mode = Input.mouse_mode
		_set_captured(true)

	func _exit_tree() -> void:
		Input.mouse_mode = _previous_mode

	func _unhandled_input(event: InputEvent) -> void:
		var captured := Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
		if event.is_action_pressed(&"ui_cancel"):
			_set_captured(false)
		elif captured and event is InputEventMouseMotion:
			player.look(event)
		elif not captured and event is InputEventMouseButton \
				and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			_set_captured(true)
		else:
			return
		get_viewport().set_input_as_handled()

	func _set_captured(captured: bool) -> void:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if captured else Input.MOUSE_MODE_VISIBLE
		player.gameplay_enabled = captured
