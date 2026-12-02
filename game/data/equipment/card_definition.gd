@tool
class_name CardDefinition
extends Resource
## A collectible ability card. Gameplay comes from its ordered Effect Items.

const RARITIES := ["normal", "magic", "rare", "legendary"]

## Stable card ID used by decks, saved collections, and drop order.
@export var id: StringName
## Name shown on the card and in the Combat Log.
@export var display_name: String
## Player-facing explanation shown on the card.
@export_multiline var description: String
## Zero-based artwork slot in the shared card illustration atlases.
@export_range(0, 63, 1, "or_greater") var art_index := 0
## Drop rarity profile used for eligible enemies and card border color.
@export_enum("normal", "magic", "rare", "legendary") var rarity := "normal"
## Shallowest campaign floor where the card may drop.
@export_range(1, 100, 1, "or_greater") var minimum_depth := 1
## Include the card in practice only. Campaign loot and permanent unlocks exclude it.
@export var training_only := false
## Optional sound played when using this card. An empty field uses the effect's default sound.
@export var use_cue: RPGSoundCue
## Effect Items resolve in order. Each row links a reusable Magic Effect and owns its tuning.
@export var effect_applications: Array[EffectApplication] = []


func validation_error() -> String:
	if id.is_empty() or display_name.strip_edges().is_empty():
		return "Give this card a stable ID and display name."
	if art_index < 0 or minimum_depth < 1 or rarity not in RARITIES:
		return "Choose a valid artwork slot, minimum floor, and card rarity."
	if effect_applications.is_empty():
		return "Add at least one Effect Item."
	for index in effect_applications.size():
		var application := effect_applications[index]
		if application == null:
			return "Assign a Magic Effect to Effect Item %d." % (index + 1)
		var error := application.validation_error()
		if not error.is_empty():
			return "Effect Item %d. %s" % [index + 1, error]
	return ""
