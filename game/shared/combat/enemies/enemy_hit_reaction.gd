extends SkeletonModifier3D
## Adds the authored reaction relative to its opening pose on the configured upper-body branches.

const FRONT := &"Hit_Front"
const BACK := &"Hit_Back"
const LEFT := &"Hit_Left"
const RIGHT := &"Hit_Right"
const CLIPS := [FRONT, BACK, LEFT, RIGHT]

class Channel:
	var bone: int
	var track: int
	var rotation: bool
	var rotation_reference := Quaternion.IDENTITY
	var position_reference := Vector3.ZERO

var _animations: Dictionary[StringName, Animation] = {}
var _channels: Dictionary[StringName, Array] = {}
var _clip: Animation
var _active_channels: Array[Channel] = []
var _elapsed := 0.0


func bind(source: AnimationPlayer, skeleton: Skeleton3D, upper_roots: Array[StringName]) -> bool:
	var animation_root := source.get_node_or_null(source.root_node)
	if upper_roots.is_empty() or animation_root == null:
		push_warning("Enemy hit reactions need upper-body bones and an animation root.")
		return false
	var skeleton_path := StringName(animation_root.get_path_to(skeleton))
	var upper_bones := PackedInt32Array()
	for name in upper_roots:
		var bone := skeleton.find_bone(name)
		if bone < 0:
			push_warning("Enemy hit reaction bone is missing: %s" % name)
			return false
		upper_bones.append(bone)
	var index := 0
	while index < upper_bones.size():
		for child in skeleton.get_bone_children(upper_bones[index]):
			if child not in upper_bones:
				upper_bones.append(child)
		index += 1
	for name: StringName in CLIPS:
		if not source.has_animation(name):
			push_warning("Enemy hit reaction clip is missing: %s" % name)
			return false
		var clip := source.get_animation(name)
		var channels: Array[Channel] = []
		for track in clip.get_track_count():
			var path := clip.track_get_path(track)
			var type := clip.track_get_type(track)
			if type not in [Animation.TYPE_ROTATION_3D, Animation.TYPE_POSITION_3D] \
					or not clip.track_is_enabled(track) or clip.track_get_key_count(track) < 2:
				continue
			if path.get_subname_count() != 1 or path.get_concatenated_names() != skeleton_path:
				continue
			var bone := skeleton.find_bone(path.get_subname(0))
			if bone not in upper_bones:
				continue
			var channel := Channel.new()
			channel.bone = bone
			channel.track = track
			channel.rotation = type == Animation.TYPE_ROTATION_3D
			if channel.rotation:
				channel.rotation_reference = clip.rotation_track_interpolate(track, 0.0).inverse()
			else:
				channel.position_reference = clip.position_track_interpolate(track, 0.0)
			channels.append(channel)
		if channels.is_empty():
			push_warning("Enemy hit reaction has no upper-body tracks: %s" % name)
			return false
		_animations[name] = clip
		_channels[name] = channels
	active = false
	return true


## `travel` is the direction the hit moves in the actor's local space. The clips name the source side.
func react(travel: Vector3) -> void:
	var name := FRONT if travel.z >= 0.0 else BACK
	if absf(travel.x) > absf(travel.z):
		name = LEFT if travel.x > 0.0 else RIGHT
	_clip = _animations[name]
	_active_channels.assign(_channels[name])
	_elapsed = 0.0
	active = true


func _process_modification_with_delta(delta: float) -> void:
	if _clip == null:
		return
	_elapsed += delta
	if _elapsed >= _clip.length:
		stop()
		return
	_apply(get_skeleton())


func stop() -> void:
	_clip = null
	active = false


## Commit the pose once so the ragdoll starts from the visible recoil.
func hold_pose() -> void:
	if _clip != null:
		_apply(get_skeleton())
		stop()


## Read a socket's pose for this modifier's upcoming evaluation without changing the skeleton.
func sample_bone_global_pose(bone: int, delta: float) -> Transform3D:
	var skeleton := get_skeleton()
	var time := _elapsed + delta
	if _clip == null or time >= _clip.length:
		return skeleton.get_bone_global_pose(bone)
	var pose := Transform3D.IDENTITY
	while bone >= 0:
		var local := skeleton.get_bone_pose(bone)
		for channel in _active_channels:
			if channel.bone != bone:
				continue
			if channel.rotation:
				var rotation := _rotation_with_recoil(channel, time, skeleton.get_bone_pose_rotation(bone))
				local.basis = Basis(rotation).scaled_local(skeleton.get_bone_pose_scale(bone))
			else:
				local.origin += _recoil_translation(channel, time) * skeleton.motion_scale
		pose = local * pose
		bone = skeleton.get_bone_parent(bone)
	return pose


func _apply(skeleton: Skeleton3D) -> void:
	for channel in _active_channels:
		var bone := channel.bone
		if channel.rotation:
			var pose := skeleton.get_bone_pose_rotation(bone)
			skeleton.set_bone_pose_rotation(bone, _rotation_with_recoil(channel, _elapsed, pose))
		else:
			var offset := _recoil_translation(channel, _elapsed) * skeleton.motion_scale
			skeleton.set_bone_pose_position(bone, skeleton.get_bone_pose_position(bone) + offset)


func _rotation_with_recoil(channel: Channel, time: float, base: Quaternion) -> Quaternion:
	var offset := channel.rotation_reference * _clip.rotation_track_interpolate(channel.track, time)
	return (base * offset).normalized()


func _recoil_translation(channel: Channel, time: float) -> Vector3:
	return _clip.position_track_interpolate(channel.track, time) - channel.position_reference
