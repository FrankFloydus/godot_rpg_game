@tool
class_name AbilityPresentationRuntime
extends RefCounted
## Resolves authored cues and attaches their playback to the event's lifetime.

const AUDIO_CLEANUP_MARGIN := 0.25
const LEGACY_GUARD_VISUALS := preload("res://shared/catalogs/combat/combat_feedback.tres")

class ResolvedCue:
	var sound_mode := AbilityCue.Mode.INHERIT
	var sound: RPGSoundCue
	var sound_source: AbilityCue
	var visual_mode := AbilityCue.Mode.INHERIT
	var visual: PackedScene
	var visual_source: AbilityCue
	var visual_lifetime := 2.0


static func resolve(ability: AbilityDefinition, event: AbilityCue.Event, fallback: AbilityCue = null) -> ResolvedCue:
	if ability == null:
		return _resolve_cues(null, null, fallback)
	if fallback == null and event == AbilityCue.Event.CHANNEL_LOOP \
			and ability.delivery_kind() == AbilityDelivery.Kind.THORNBACK_GUARD:
		fallback = AbilityCue.new()
		fallback.event = event
		fallback.visual_mode = AbilityCue.Mode.OVERRIDE
		fallback.visual = LEGACY_GUARD_VISUALS.thornback_guard_loop
	var shared := AbilityPresentation.find(ability.presentation.cues, event) if ability.presentation != null else null
	var override := AbilityPresentation.find(ability.presentation_overrides, event)
	return _resolve_cues(shared, override, fallback)


static func _resolve_cues(shared: AbilityCue, override: AbilityCue, fallback: AbilityCue = null) -> ResolvedCue:
	if shared == null and override == null and fallback == null:
		return null
	var result := ResolvedCue.new()
	var sound_source := override if override != null and override.sound_mode != AbilityCue.Mode.INHERIT else shared
	if sound_source == null or sound_source.sound_mode == AbilityCue.Mode.INHERIT:
		sound_source = fallback
	if sound_source != null and sound_source.sound_mode != AbilityCue.Mode.INHERIT:
		result.sound_source = sound_source
		result.sound_mode = sound_source.sound_mode
		result.sound = sound_source.sound if result.sound_mode == AbilityCue.Mode.OVERRIDE else null
	var visual_source := override if override != null and override.visual_mode != AbilityCue.Mode.INHERIT else shared
	if visual_source == null or visual_source.visual_mode == AbilityCue.Mode.INHERIT:
		visual_source = fallback
	if visual_source != null and visual_source.visual_mode != AbilityCue.Mode.INHERIT:
		result.visual_source = visual_source
		result.visual_mode = visual_source.visual_mode
		result.visual = visual_source.visual if result.visual_mode == AbilityCue.Mode.OVERRIDE else null
		result.visual_lifetime = visual_source.visual_lifetime
	return result


static func replaces_visual(ability: AbilityDefinition, event: AbilityCue.Event, fallback: AbilityCue = null) -> bool:
	var cue := resolve(ability, event, fallback)
	return cue != null and cue.visual_mode != AbilityCue.Mode.INHERIT


static func replaces_sound(ability: AbilityDefinition, event: AbilityCue.Event) -> bool:
	var cue := resolve(ability, event)
	return cue != null and cue.sound_mode != AbilityCue.Mode.INHERIT


## Plays a transient cue at a fixed world point, even when its parent is moving.
static func play_at(ability: AbilityDefinition, event: AbilityCue.Event, parent: Node3D,
		world_position: Vector3, direction := Vector3.ZERO) -> void:
	_play_at(resolve(ability, event), parent, world_position, direction)


## Retains the impact sound when no hit visual should attach to the target.
static func play_sound_at(ability: AbilityDefinition, event: AbilityCue.Event, parent: Node3D,
		world_position: Vector3) -> void:
	_play_at(resolve(ability, event), parent, world_position, Vector3.ZERO, false)


## Plays a secondary action's own cue at its world point.
static func play_cue_at(cue: AbilityCue, parent: Node3D, world_position: Vector3,
		direction := Vector3.ZERO) -> void:
	_play_at(_resolve_cues(null, cue), parent, world_position, direction)


static func _play_at(cue: ResolvedCue, parent: Node3D, world_position: Vector3,
		direction: Vector3, include_visual := true) -> void:
	if not _can_attach(parent) or not world_position.is_finite():
		return
	if cue == null:
		return
	var stream := _sound_stream(cue.sound, false)
	var visual_scene := cue.visual if include_visual else null
	if stream == null and visual_scene == null:
		return
	var scope := Node3D.new()
	scope.top_level = true
	parent.add_child(scope)
	scope.global_position = world_position
	if direction.is_finite() and not direction.is_zero_approx():
		var forward := direction.normalized()
		var up := Vector3.FORWARD if absf(forward.dot(Vector3.UP)) > 0.99 else Vector3.UP
		scope.look_at(world_position + forward, up)
	var visual := _add_visual(scope, visual_scene)
	var emitter := _add_sound(scope, cue.sound, stream)
	var lifetime := 0.0
	if visual != null:
		lifetime = maxf(cue.visual_lifetime, 0.05)
		_after(scope, lifetime, visual.queue_free)
	if emitter != null:
		lifetime = maxf(lifetime, _one_shot_duration(cue.sound))
		if visual == null:
			emitter.finished.connect(scope.queue_free, CONNECT_ONE_SHOT)
	if lifetime > 0.0:
		_after(scope, lifetime, scope.queue_free)
	else:
		scope.queue_free()


## Starts a cue that follows its anchor. The owner calls stop when the phase or flight ends.
## A non-looping sound finishes naturally while the visual remains attached.
static func start_attached(ability: AbilityDefinition, event: AbilityCue.Event, anchor: Node3D,
		offset := Vector3.ZERO, loop_audio := true, fallback: AbilityCue = null) -> Node3D:
	if not _can_attach(anchor) or not offset.is_finite():
		return null
	var cue := resolve(ability, event, fallback)
	if cue == null:
		return null
	var stream := _sound_stream(cue.sound, loop_audio)
	if stream == null and cue.visual == null:
		return null
	var scope := Node3D.new()
	scope.position = offset
	anchor.add_child(scope)
	var visual := _add_visual(scope, cue.visual)
	var emitter := _add_sound(scope, cue.sound, stream)
	if visual == null and emitter == null:
		scope.queue_free()
		return null
	if emitter != null and not loop_audio:
		var on_finished := emitter.queue_free if visual != null else scope.queue_free
		emitter.finished.connect(on_finished, CONNECT_ONE_SHOT)
	return scope


static func stop(scope: Node3D, audio_fade := 0.0) -> void:
	if not is_instance_valid(scope) or scope.is_queued_for_deletion():
		return
	scope.hide()
	var fade: Tween
	for child: Node in scope.get_children():
		if not child is AudioStreamPlayer3D:
			continue
		if audio_fade > 0.0 and child.playing and scope.is_inside_tree():
			if fade == null:
				fade = scope.create_tween().set_parallel(true)
			fade.tween_property(child, "volume_linear", 0.0, audio_fade)
		else:
			child.stop()
	if fade != null:
		fade.chain().tween_callback(scope.queue_free)
	else:
		scope.queue_free()


static func _can_attach(parent: Node3D) -> bool:
	return is_instance_valid(parent) and parent.is_inside_tree() and not parent.is_queued_for_deletion()


static func _sound_stream(sound: RPGSoundCue, loop_audio: bool) -> AudioStream:
	# The dummy driver has no real playback clock in fixed-rate headless fixtures.
	if sound == null or (DisplayServer.get_name() == "headless" and AudioServer.get_driver_name() == "Dummy"):
		return null
	return sound.make_ambience() if loop_audio else sound.make_one_shot()


static func _add_sound(scope: Node3D, sound: RPGSoundCue, stream: AudioStream) -> AudioStreamPlayer3D:
	if stream == null:
		return null
	var emitter := AudioStreamPlayer3D.new()
	emitter.stream = stream
	emitter.volume_db = sound.volume_db
	scope.add_child(emitter)
	emitter.play()
	return emitter


static func _add_visual(scope: Node3D, scene: PackedScene) -> Node3D:
	if scene == null or not scene.can_instantiate():
		return null
	var node := scene.instantiate()
	if not node is Node3D:
		node.free()
		return null
	var visual := node as Node3D
	visual.top_level = false
	scope.add_child(visual)
	return visual


static func _one_shot_duration(sound: RPGSoundCue) -> float:
	var duration := 0.0
	for clip: AudioStream in sound.clips:
		if clip != null:
			duration = maxf(duration, clip.get_length())
	return duration * (1.0 + sound.pitch_variation) + AUDIO_CLEANUP_MARGIN


static func _after(scope: Node, seconds: float, action: Callable) -> void:
	var timer := Timer.new()
	timer.one_shot = true
	timer.timeout.connect(action)
	timer.timeout.connect(timer.queue_free)
	scope.add_child(timer)
	timer.start(seconds)
