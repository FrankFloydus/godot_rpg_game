@tool
extends Node3D
## Base controller for target beam scenes. Endpoints are supplied in world space.

signal drain_pulsed
signal surface_impacted(point: Vector3, normal: Vector3)

const RECEIVER_DEPTH := 1.30

var contact_point := Vector3.ZERO
var visual_endpoint := Vector3.INF
var receiver_weight := 0.0
var _segment_origin := Vector3.INF
var _rendered_origin := Vector3.INF
var _receiving_camera: Camera3D


func set_segment(from: Vector3, to: Vector3, receiver: Camera3D = null) -> void:
	_segment_origin = from
	contact_point = to
	_receiving_camera = receiver
	_refresh_segment()


func _refresh_segment() -> void:
	if not _segment_origin.is_finite():
		return
	var endpoint := _receiver_endpoint()
	if _rendered_origin.is_equal_approx(_segment_origin) and visual_endpoint.is_equal_approx(endpoint):
		return
	_rendered_origin = _segment_origin
	visual_endpoint = endpoint
	var displacement := endpoint - _segment_origin
	var distance := displacement.length()
	visible = distance > 0.001
	if visible:
		var up := Vector3.FORWARD if absf(displacement.y) / distance > 0.98 else Vector3.UP
		global_transform = Transform3D(Basis.looking_at(displacement, up), _segment_origin)
		_resize_segment(distance)


func _receiver_endpoint() -> Vector3:
	receiver_weight = 0.0
	var camera := _receiving_camera
	if not is_instance_valid(camera) or not camera.is_inside_tree() or not camera.is_current():
		return contact_point
	var view := camera.get_viewport().get_visible_rect()
	var source_depth := -(camera.get_camera_transform().affine_inverse() * _segment_origin).z
	if source_depth <= camera.near * 4.0:
		return contact_point
	var source_pixel := camera.unproject_position(_segment_origin)
	var source_offset := (source_pixel - view.get_center()).abs() / view.size
	receiver_weight = 1.0 - smoothstep(0.46, 0.68, maxf(source_offset.x, source_offset.y))
	# Leave the animated first-person equipment in front of the receiver flare.
	var depth := minf(maxf(RECEIVER_DEPTH, camera.near * 2.0), source_depth - camera.near * 2.0)
	return contact_point.lerp(camera.project_position(view.get_center(), depth), receiver_weight)


func _resize_segment(_distance: float) -> void:
	pass


func pulse_drain() -> void:
	drain_pulsed.emit()


func pulse_blocked() -> void:
	pass


func play_surface_impact(point: Vector3, normal: Vector3) -> void:
	surface_impacted.emit(point, normal)


## The gameplay link is already closed. A specific visual may keep a short release tail.
func finish_drain(_interrupted := false) -> void:
	hide()
	queue_free()
