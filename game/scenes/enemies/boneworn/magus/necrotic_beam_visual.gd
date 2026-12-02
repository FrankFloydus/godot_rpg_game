@tool
extends "res://shared/combat/effects/target_beam_visual.gd"

const SURFACE_IMPACT := preload("res://scenes/enemies/boneworn/magus/life_drain_surface_impact.tscn")
const SPARK_MESH := preload("res://scenes/enemies/boneworn/magus/necrotic_beam_spark.tres")
const RECEIVER_SMOKE_SCALE := 0.12

@export_group("Energy")
## Nominal diameter of the bright filament in world meters.
@export_range(0.01, 0.25, 0.005, "suffix:m") var core_width := 0.05:
	set(value):
		core_width = value
		_apply_tuning()
## Diameter containing the faint filaments around the core in world meters.
@export_range(0.03, 0.55, 0.005, "suffix:m") var halo_width := 0.17:
	set(value):
		halo_width = value
		_apply_tuning()
## Emission multiplier for the narrow core.
@export_range(0.0, 5.0, 0.05) var core_intensity := 1.65:
	set(value):
		core_intensity = value
		_apply_tuning()
## Emission multiplier for the loose filaments outside the core.
@export_range(0.0, 3.0, 0.05) var halo_intensity := 0.55:
	set(value):
		halo_intensity = value
		_apply_tuning()
## Color of the darker energy between bright filaments.
@export var energy_color := Color(0.28, 0.52, 0.15):
	set(value):
		energy_color = value
		_apply_tuning()
## Color at the luminous center and on the strongest filaments.
@export var filament_color := Color(0.75, 0.90, 0.49):
	set(value):
		filament_color = value
		_apply_tuning()
## Speed of the drifting beam filaments. Receiver motion has a separate control.
@export_range(0.0, 20.0, 0.05) var flow_speed := 1.0:
	set(value):
		flow_speed = value
		_apply_tuning()

@export_group("Beam Particles")
## Opacity of the smoke particles along the beam and around the world-space contact.
@export_range(0.0, 2.0, 0.05) var smoke_intensity := 0.80:
	set(value):
		smoke_intensity = value
		_apply_tuning()
## Visibility of the velocity-aligned beam and world-space contact sparks.
@export_range(0.0, 2.0, 0.05) var sparks_intensity := 0.85:
	set(value):
		sparks_intensity = value
		_apply_tuning()
@export_group("Receiver Impact")
## Color of the smoke at the first-person receiver, independent of the beam colors.
@export var receiver_impact_color := Color(0.4304, 0.6416, 0.2588):
	set(value):
		receiver_impact_color = value
		_apply_tuning()
## Size of the first-person smoke volume at the end of the visible beam.
@export_range(0.15, 25.5, 0.01, "suffix:m") var receiver_impact_size := 1.03:
	set(value):
		receiver_impact_size = value
		_apply_tuning()
## Brightness of the first-person smoke volume during a sustained channel.
@export_range(0.0, 3.0, 0.05) var receiver_impact_intensity := 1.0:
	set(value):
		receiver_impact_intensity = value
		_apply_tuning()
## Visibility of the loose smoke around the compact center.
@export_range(0.0, 1.5, 0.05) var receiver_trail_opacity := 1.0:
	set(value):
		receiver_trail_opacity = value
		_apply_tuning()
## Speed of the shifting texture around the receiver impact.
@export_range(0.0, 25.0, 0.05) var receiver_flow_speed := 1.65:
	set(value):
		receiver_flow_speed = value
		_apply_tuning()
## Time for the impact flash to build and decay on contact or a gameplay tick.
@export_range(0.08, 0.50, 0.01, "suffix:s") var contact_pulse_seconds := 0.19

@export_group("Camera Distance Fade")
## Distance at which the beam core and outer layer begin to disappear near the camera.
@export_range(0.05, 2.5, 0.05, "suffix:m") var near_fade_start := 0.65:
	set(value):
		near_fade_start = value
		_apply_tuning()
## Distance at which the outer layer reaches full opacity. The core and particles keep their own safety margins.
@export_range(0.10, 4.0, 0.05, "suffix:m") var near_fade_end := 1.80:
	set(value):
		near_fade_end = value
		_apply_tuning()

@export_group("Beam Launch")
## Time for the visible front to travel from the casting palm to the receiver.
@export_range(0.08, 0.45, 0.01, "suffix:s") var extension_seconds := 0.24

@export_group("Fade Out")
## Time for the core to contract and the outer filaments and smoke to dissipate on completion or interruption.
@export_range(0.08, 0.65, 0.01, "suffix:s") var fade_out_seconds := 0.32

@export_group("World Contact")
## Brightness of the body contact seen from an external camera.
@export_range(0.0, 3.0, 0.05) var contact_intensity := 0.60:
	set(value):
		contact_intensity = value
		_apply_tuning()
## Size multiplier for the sparks and smoke where World geometry interrupts the beam.
@export_range(0.25, 2.5, 0.05) var wall_impact_scale := 1.0

@export_group("Editor Preview")
## Length of the preview segment in the 3D editor. Actual gameplay length follows the target.
@export_range(0.1, 10.0, 0.1, "suffix:m") var preview_length := 4.0:
	set(value):
		preview_length = value
		if Engine.is_editor_hint() and is_instance_valid(_shaft):
			_resize_segment(preview_length)
## Show the receiving player's impact at the endpoint in the 3D editor.
@export var preview_show_receiver_impact := true:
	set(value):
		preview_show_receiver_impact = value
		_apply_tuning()
## Scrub the receiver impact between rest, peak and recovery in the 3D editor.
@export_range(0.0, 1.0, 0.01) var preview_impact_phase := 0.43:
	set(value):
		preview_impact_phase = value
		_apply_tuning()

@onready var _shaft: GPUParticles3D = $Shaft
@onready var _shaft_process := _shaft.process_material as ShaderMaterial
@onready var _mist: GPUParticles3D = $Mist
@onready var _motes: GPUParticles3D = $Motes
@onready var _impact: Node3D = $Impact
@onready var _receiver_smoke: GPUParticles3D = $Impact/ReceiverSmoke
@onready var _world_contact: GPUParticles3D = $Impact/WorldContact
@onready var _endpoint_motes: GPUParticles3D = $Impact/Motes
@onready var _endpoint_smoke: GPUParticles3D = $Impact/Smoke

var _contact_elapsed := INF
var _opening_elapsed := 0.0
var _displayed_fraction := 1.0
var _segment_distance := 0.0
var _release_elapsed := 0.0
var _carrier_visibility := 1.0
var _finishing := false
var _world_surface_hit := false


func _ready() -> void:
	for emitter in [_motes, _endpoint_motes]:
		if not emitter.draw_pass_1 is QuadMesh:
			# Old scene instances used sphere motes without fade or velocity alignment.
			emitter.draw_pass_1 = SPARK_MESH
	_apply_tuning()
	if Engine.is_editor_hint():
		_resize_segment(preview_length)
	else:
		# Sample the player camera after its roll, recoil, and interpolated translation.
		process_priority = 20
		physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		_displayed_fraction = 0.0
		_update_beam_width()
		_update_segment_geometry()
		_apply_particle_visibility()
	set_process(not Engine.is_editor_hint())


func pulse_drain() -> void:
	if Engine.is_editor_hint():
		return
	_contact_elapsed = 0.0
	super.pulse_drain()


func pulse_blocked() -> void:
	_contact_elapsed = 0.0


func finish_drain(interrupted := false) -> void:
	if Engine.is_editor_hint() or _finishing:
		return
	if not is_inside_tree():
		queue_free()
		return
	if interrupted:
		_contact_elapsed = INF
	_finishing = true
	var last_transform := global_transform
	top_level = true
	global_transform = last_transform
	reset_physics_interpolation()
	for emitter in [_mist, _motes, _receiver_smoke, _world_contact, _endpoint_motes, _endpoint_smoke]:
		emitter.emitting = false
	set_process(true)


func play_surface_impact(point: Vector3, normal: Vector3) -> void:
	if Engine.is_editor_hint():
		return
	_world_surface_hit = true
	var caster := get_parent()
	var space := caster.get_parent() as Node3D if is_instance_valid(caster) else null
	if is_instance_valid(space) and not normal.is_zero_approx():
		var splash := SURFACE_IMPACT.instantiate() as Node3D
		space.add_child(splash, true)
		var out := normal.normalized()
		var up := Vector3.FORWARD if absf(out.y) > 0.98 else Vector3.UP
		var basis := Basis.looking_at(out, up).scaled(Vector3.ONE * wall_impact_scale)
		splash.global_transform = Transform3D(basis, point + out * 0.03)
		splash.reset_physics_interpolation()
	super.play_surface_impact(point, normal)


func _process(delta: float) -> void:
	if not _finishing and _displayed_fraction < 1.0:
		_opening_elapsed += delta
		var progress := clampf(_opening_elapsed / maxf(extension_seconds, 0.001), 0.0, 1.0)
		_displayed_fraction = smoothstep(0.0, 1.0, progress)
		_update_beam_width()
		_update_segment_geometry()
		_apply_particle_visibility()
		if _displayed_fraction >= 1.0:
			_contact_elapsed = 0.0
	_refresh_segment()
	_contact_elapsed += delta
	if _finishing:
		_release_elapsed += delta
		_carrier_visibility = 1.0 - smoothstep(0.0, fade_out_seconds, _release_elapsed)
		_shaft.set_instance_shader_parameter(&"carrier_visibility", _carrier_visibility)
		_update_beam_width()
		_apply_particle_visibility()
		if _release_elapsed >= fade_out_seconds:
			queue_free()
	_update_receiver_impact()


func _apply_tuning() -> void:
	if not is_instance_valid(_shaft):
		return
	var fade := Vector2(near_fade_start, maxf(near_fade_end, near_fade_start + 0.05))
	_update_beam_width()
	_shaft.visible = (core_intensity > 0.0 and core_width > 0.0) or (halo_intensity > 0.0 and halo_width > 0.0)
	_shaft.extra_cull_margin = maxf(core_width, halo_width) * 1.6
	_shaft.set_instance_shader_parameter(&"core_intensity", core_intensity)
	_shaft.set_instance_shader_parameter(&"halo_intensity", halo_intensity)
	_shaft.set_instance_shader_parameter(&"energy_tint", energy_color)
	_shaft.set_instance_shader_parameter(&"filament_tint", filament_color)
	_shaft.set_instance_shader_parameter(&"flow_speed", flow_speed)
	_shaft.set_instance_shader_parameter(&"camera_fade", fade)
	_receiver_smoke.set_instance_shader_parameter(&"smoke_intensity", receiver_impact_intensity)
	_receiver_smoke.set_instance_shader_parameter(&"smoke_extent", receiver_trail_opacity)
	_receiver_smoke.set_instance_shader_parameter(&"smoke_motion_speed", receiver_flow_speed)
	_receiver_smoke.set_instance_shader_parameter(&"smoke_tint", receiver_impact_color)
	_receiver_smoke.scale = Vector3.ONE * receiver_impact_size * RECEIVER_SMOKE_SCALE
	_world_contact.set_instance_shader_parameter(&"smoke_intensity", contact_intensity)
	_world_contact.set_instance_shader_parameter(&"smoke_tint", energy_color.lerp(filament_color, 0.32))
	_update_receiver_impact()
	_mist.set_instance_shader_parameter(&"camera_fade",
		Vector2(maxf(fade.x, 0.85), maxf(fade.y, 1.6)))
	_motes.set_instance_shader_parameter(&"camera_fade",
		Vector2(maxf(fade.x + 0.25, 0.95), maxf(fade.y + 0.53, 1.78)))
	var contact_fade := Vector2(maxf(fade.x, 1.2), maxf(fade.y, 1.85))
	for layer in [_endpoint_motes, _endpoint_smoke]:
		layer.set_instance_shader_parameter(&"camera_fade", contact_fade)
	_apply_particle_visibility()


func _update_receiver_impact() -> void:
	var editor := Engine.is_editor_hint()
	var receiver_share := float(preview_show_receiver_impact) if editor else receiver_weight
	var coverage := receiver_share * _carrier_visibility * minf(receiver_impact_intensity, 1.0)
	_receiver_smoke.visible = coverage > 0.001
	_receiver_smoke.set_instance_shader_parameter(&"coverage", coverage)
	var phase := preview_impact_phase if editor else _contact_elapsed / maxf(contact_pulse_seconds, 0.001)
	phase = clampf(phase, 0.0, 1.0)
	var pulse := smoothstep(0.0, 0.15, phase) * (1.0 - smoothstep(0.26, 1.0, phase))
	_receiver_smoke.set_instance_shader_parameter(&"smoke_pulse", pulse)
	var world_share := 0.0 if _world_surface_hit else 1.0 - receiver_share
	var world_coverage := world_share * _carrier_visibility * minf(contact_intensity, 1.0)
	_world_contact.visible = world_coverage > 0.001
	_world_contact.set_instance_shader_parameter(&"coverage", world_coverage)
	_world_contact.set_instance_shader_parameter(&"smoke_pulse", pulse)
	_endpoint_smoke.visible = world_share > 0.001 and smoke_intensity > 0.0
	_endpoint_motes.visible = world_share > 0.001 and sparks_intensity > 0.0


func _update_beam_width() -> void:
	var width_fraction := maxf(smoothstep(0.0, 0.82, _displayed_fraction), 0.001)
	width_fraction *= lerpf(0.30, 1.0, _carrier_visibility)
	_shaft.set_instance_shader_parameter(&"core_width", width_fraction * core_width)
	_shaft.set_instance_shader_parameter(&"halo_width", width_fraction * halo_width)


func _apply_particle_visibility() -> void:
	var strength := _carrier_visibility * _displayed_fraction
	for emitter in [_mist, _endpoint_smoke]:
		emitter.set_instance_shader_parameter(&"particle_energy", smoke_intensity * strength)
	for emitter in [_motes, _endpoint_motes]:
		emitter.set_instance_shader_parameter(&"particle_energy", sparks_intensity * strength)


func _resize_segment(distance: float) -> void:
	_segment_distance = distance
	_update_segment_geometry()


func _update_segment_geometry() -> void:
	var distance := maxf(_segment_distance * _displayed_fraction, 0.001)
	_shaft_process.set_shader_parameter(&"segment_length", distance)
	_shaft.visibility_aabb = AABB(Vector3(-0.45, -0.45, -distance - 0.45),
		Vector3(0.9, 0.9, distance + 0.9))
	for emitter in [_mist, _motes]:
		emitter.position.z = -distance * 0.5
		var process := emitter.process_material as ParticleProcessMaterial
		var extents := process.emission_box_extents
		extents.z = distance * 0.46
		process.emission_box_extents = extents
		emitter.visibility_aabb = AABB(Vector3(-0.5, -0.5, -distance * 0.5 - 0.4),
			Vector3(1.0, 1.0, distance + 0.8))
	_impact.position.z = -distance
	_impact.visible = _displayed_fraction >= 1.0
	# The contact follows the receiver while the emitted smoke keeps its upright drift.
	_receiver_smoke.global_basis = Basis.from_scale(Vector3.ONE * receiver_impact_size * RECEIVER_SMOKE_SCALE)
	_world_contact.position.z = minf(distance * 0.20, 0.19)
	_world_contact.scale = Vector3.ONE * clampf(distance * 0.12, 0.21, 0.36)
