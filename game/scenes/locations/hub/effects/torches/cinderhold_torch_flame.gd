@tool
extends Node3D

const BAKE_FRAME_RATE := 24.0
const BAKE_FRAME_COUNT := 96.0

@export_group("Torch Light")
@export var light_enabled := true:
	set(value):
		light_enabled = value
		_apply_light()
@export var light_color := Color(1.0, 0.6156863, 0.39215687):
	set(value):
		light_color = value
		_apply_light()
@export var light_energy := 1.28:
	set(value):
		light_energy = value
		_apply_light()
@export var light_flicker := 0.10:
	set(value):
		light_flicker = value
		_apply_light()
@export var light_range := 4.85:
	set(value):
		light_range = value
		_apply_light()
@export var light_attenuation := 1.38:
	set(value):
		light_attenuation = value
		_apply_light()
@export var light_position := Vector3(0.0, 0.262, 0.239):
	set(value):
		light_position = value
		_apply_light()
@export var light_specular := 0.5:
	set(value):
		light_specular = value
		_apply_light()
@export var light_indirect_energy := 1.0:
	set(value):
		light_indirect_energy = value
		_apply_light()
@export_flags_3d_render var light_cull_mask := 0xfffff:
	set(value):
		light_cull_mask = value
		_apply_light()

@export_group("Torch Shadows")
@export var shadows_enabled := false:
	set(value):
		shadows_enabled = value
		_apply_light()
@export var shadow_bias := 0.1:
	set(value):
		shadow_bias = value
		_apply_light()
@export var shadow_normal_bias := 1.0:
	set(value):
		shadow_normal_bias = value
		_apply_light()
@export var shadow_mode := OmniLight3D.SHADOW_CUBE:
	set(value):
		shadow_mode = value
		_apply_light()

@onready var _flame: GPUParticles3D = $Flame
@onready var _torch_light: OmniLight3D = $TorchLight

var _burn_time := 0.0


func _ready() -> void:
	# Adjacent torches share the flipbook and start at different frames.
	_burn_time = global_position.dot(Vector3(0.63, 0.87, 0.29))
	_apply_light()
	_update_burn()


func _process(delta: float) -> void:
	_burn_time += delta
	_update_burn()


func _update_burn() -> void:
	var cursor := fposmod(_burn_time * BAKE_FRAME_RATE, BAKE_FRAME_COUNT)
	_flame.set_instance_shader_parameter(&"frame_cursor", cursor)
	if _torch_light.visible:
		var flutter := 0.52 * sin(_burn_time * 7.3) + 0.32 * sin(_burn_time * 11.9 + 1.2)
		flutter += 0.16 * sin(_burn_time * 24.7 + 0.6)
		_torch_light.light_energy = light_energy * (1.0 + light_flicker * flutter)


func _apply_light() -> void:
	var light := get_node_or_null("TorchLight") as OmniLight3D
	if light == null:
		return
	light.visible = light_enabled
	light.position = light_position
	light.light_color = light_color
	light.light_energy = light_energy
	light.omni_range = light_range
	light.omni_attenuation = light_attenuation
	light.light_specular = light_specular
	light.light_indirect_energy = light_indirect_energy
	light.light_cull_mask = light_cull_mask
	light.shadow_enabled = shadows_enabled
	light.shadow_bias = shadow_bias
	light.shadow_normal_bias = shadow_normal_bias
	light.omni_shadow_mode = shadow_mode
