@tool
class_name AbilityCue
extends Resource
## Sound and visual choices for one event during an ability.

enum Event { WINDUP, RELEASE, FLIGHT, WARNING, IMPACT, CHANNEL_LOOP, END, INTERRUPTED }
enum Mode { INHERIT, OVERRIDE, NONE }

## The moment when these choices are used. An ability only plays events emitted by its delivery.
@export var event: Event = Event.RELEASE
## Inherit uses the preset or built-in sound. Override plays this cue. None makes this event silent.
@export var sound_mode: Mode = Mode.INHERIT
## Sound with its own audio variations, volume, and pitch. Used when Sound Mode is Override.
@export var sound: RPGSoundCue
## Inherit uses the preset or built-in visual. Override spawns this scene. None hides the event visual.
@export var visual_mode: Mode = Mode.INHERIT
## Visual scene rooted at a Node3D. Its local origin is aligned to the event's position.
@export var visual: PackedScene
## Seconds to retain a detached visual. Attached cast and flight visuals end with their phase.
@export_range(0.05, 30.0, 0.05, "or_greater", "suffix:s") var visual_lifetime := 2.0


static func label(value: Event) -> String:
	var key: Variant = Event.find_key(value)
	return String(key).capitalize() if key != null else "Unknown event"
