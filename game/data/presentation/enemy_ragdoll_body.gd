@tool
class_name EnemyRagdollBody
extends Resource
## A simulated body attached to a deform bone, with an explicit physical parent.

enum Shape { CAPSULE, BOX, SPHERE }
enum CombatRegion { AUTOMATIC, HEAD, OTHER }

## Deform bone that takes this body's motion and defines the local frame for its collider and joint.
@export var bone: StringName
## Bone of the body this joint connects to. Leave empty on the single root body.
@export var parent_bone: StringName

@export_group("Combat")
## Automatic recognizes conventional head bones. Head uses this body's collision volume as a head hit region.
## Other excludes this body from head-hit checks, even if its bone has a conventional head name.
@export var combat_region: CombatRegion = CombatRegion.AUTOMATIC

@export_group("Collider")
## Shape used by this body when it collides with terrain.
@export var shape := Shape.CAPSULE
## Collider center in the simulated bone's local space, in metres at the rig's authored scale.
@export var offset := Vector3.ZERO
## Collider orientation in the bone's local space, in degrees. The capsule axis is local +Y.
@export var rotation_degrees := Vector3.ZERO
## Full box dimensions along the collider's X, Y, and Z axes, in metres.
@export var size := Vector3(0.12, 0.18, 0.12)
## Capsule or sphere radius in metres at the rig's authored scale.
@export_range(0.005, 2.0, 0.001, "or_greater", "suffix:m") var radius := 0.06
## Total end-to-end capsule height in metres, including its rounded caps.
@export_range(0.01, 4.0, 0.001, "or_greater", "suffix:m") var height := 0.18
## Mass of this body in kilograms at the rig's authored scale.
@export_range(0.05, 100.0, 0.05, "or_greater", "suffix:kg") var mass := 1.0
## Terrain contact friction. Higher values resist sliding on the ground.
@export_range(0.0, 1.0, 0.01) var friction := 0.85
## Terrain contact bounce. Zero absorbs the impact and higher values rebound more.
@export_range(0.0, 1.0, 0.01) var restitution := 0.0

@export_group("Joint")
## Joint anchor relative to the simulated bone's origin, in its local space in metres.
@export var joint_offset := Vector3.ZERO
## Joint orientation in the bone's local space, in degrees. Its roll axis defaults to bone-local +Y.
@export var joint_rotation_degrees := Vector3.ZERO
## Maximum swing either way about the joint's local Y axis, in degrees.
@export_range(0.0, 179.9, 0.1, "degrees") var swing_y_degrees := 38.0
## Maximum swing either way about the joint's local Z axis, in degrees.
@export_range(0.0, 179.9, 0.1, "degrees") var swing_z_degrees := 38.0
## Lower roll limit around the joint's local X axis relative to its starting pose, in degrees.
@export_range(-180.0, 180.0, 1.0, "degrees") var twist_min_degrees := -16.0
## Upper roll limit around the joint's local X axis relative to its starting pose, in degrees.
@export_range(-180.0, 180.0, 1.0, "degrees") var twist_max_degrees := 16.0
## Maximum resistance to joint rotation, in newton metres. Zero lets the joint move freely within its limits.
@export_range(0.0, 100.0, 0.05, "or_greater", "suffix:N·m") var joint_friction := 0.0

@export_group("Rig followers")
## Extra deform branches that inherit this body without needing their own joint or collider.
@export var followers: Array[StringName] = []
