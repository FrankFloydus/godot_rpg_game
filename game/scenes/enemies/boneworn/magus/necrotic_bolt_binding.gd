@tool
extends EnemyAbilityBinding
## Connects the Magus's uninterrupted cast clip to the shared projectile commit.

## Seconds into the imported cast clip at which the bolt leaves the skull socket.
@export_range(0.0, 5.0, 0.0001, "or_greater", "suffix:s") var release_time := 0.7322
