# Gameplay AI agent guide

Applies to the [ai directory](../../game/shared/combat/ai/).

Read the [combat, player, and enemy AI guide](../combat/combat-and-player.md) and the [native AI addon guide](native-addon-guide.md) for ownership. This directory contains godot_rpg_game's game behavior tree and encounter pacing.

- Update the combat guide and any affected linked guides in the same change whenever you add, modify, move, or delete a file in this package. Keep driver ownership, blackboard contracts, editor paths, and verification current.
- Keep behavior tree facts and callbacks in sync with the shared enemy runtime. Preserve selector order, entry conditions, cleanup, and pack admission when editing an existing task.
- Keep per-enemy moves in the archetype and shared world-space target and navigation handling in the coordinated AI path. Encounter pacing adjusts attack costs. The Training Ground owns practice roster placement.
- Keep actor visibility separate from the actual muzzle and projectile path. Read [ballistic authoring and verification](../combat/combat-and-player.md#author-and-check-ballistic-projectiles) and [Skyrim bow skeleton findings](../research/reference-game-systems.md#skyrim-bow-skeleton-combat) before changing shot prediction, cover clearance, or range recovery.
- Verify the native runner and a real Training Ground fight. Exercise perception, route recovery, attack budget, and interruption where affected.
