@tool
extends EnemyAbilityBinding
## The Magus's adjustable light and glow in an authored hand or staff pose.

@export_group("Cast Focus")
## The mesh and optional CastGlow light that follow the casting bone.
@export var focus_scene: PackedScene
## Visual shader tint of the source energy and of the Necrotic Bolt.
@export var energy_tint := Color(0.82, 0.52, 1.14)
## Color of the local light cast onto the Magus and its surroundings.
@export var glow_color := Color(0.72, 0.47, 1.0)
## Size of the source energy mesh at the end of the windup or during a channel.
@export_range(0.001, 2.0, 0.001, "or_greater", "suffix:m") var focus_size := 0.14
## Maximum local light energy at the end of the windup or during a channel.
@export_range(0.0, 10.0, 0.01, "or_greater") var glow_energy := 1.85
## Blend of the light's position toward the chest. Zero keeps it at the casting bone.
@export_range(0.0, 1.0, 0.01) var glow_toward_chest := 0.24
