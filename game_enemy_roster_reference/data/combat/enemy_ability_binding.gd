@tool
class_name EnemyAbilityBinding
extends Resource
## An actor's authored animation and attachment points for a shared ability.

## The shared ability implemented by this binding.
@export var ability: AbilityDefinition

@export_group("Rig")
## Bone that releases the projectile or positions the windup visual. An empty field uses the actor's usual origin.
@export var cast_bone: StringName
## Bone that carries the visual while the actor channels. An empty field inherits the cast bone.
@export var channel_bone: StringName

@export_group("Animation")
## Exact AnimationPlayer clip sampled before release. An empty field uses the ability's named Windup clip.
@export var windup_clip: StringName
## Exact AnimationPlayer clip sampled at release. An empty field uses the ability's named Strike clip.
@export var release_clip: StringName
## Exact AnimationPlayer clip played once on channel start before its loop. An empty field uses the named intro clip when available.
@export var channel_intro_clip: StringName
## Exact looping AnimationPlayer clip for this channel. An empty field uses the ability's named Channel clip.
@export var channel_clip: StringName
## Multiplier applied to the ability's windup seconds for this actor's performance.
@export_range(0.05, 4.0, 0.001, "or_greater", "suffix:x") var windup_scale := 1.0
## Use the full duration of the selected release clip when timing its pose.
@export var use_release_clip_duration := false

@export_group("Channel")
## Keep this actor facing the target during an active channel when the delivery also enables facing.
@export var track_target_during_channel := true
