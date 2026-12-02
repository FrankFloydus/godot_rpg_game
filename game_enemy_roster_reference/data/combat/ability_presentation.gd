@tool
class_name AbilityPresentation
extends Resource
## Reusable sound and visual choices shared by one or more abilities.

## Name shown in Workbench when this presentation is linked by an ability.
@export var display_name: String
## Event defaults. Each event has one row, with the sound and visual chosen independently.
@export var cues: Array[AbilityCue] = []


static func find(cue_list: Array[AbilityCue], event: AbilityCue.Event) -> AbilityCue:
	for cue: AbilityCue in cue_list:
		if cue != null and cue.event == event:
			return cue
	return null
