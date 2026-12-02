# Enemy authoring

Applies to the [enemies directory](../../game/scenes/enemies/).

This directory is the home for new active enemy families and their runtime assets. The [Boneworn Magus](../../game/scenes/enemies/boneworn/magus/boneworn_magus_enemy.tscn) is the first active entry and can use Necrotic Bolt in Training Ground. The [pre-reset reference project](../../game_enemy_roster_reference/project.godot) contains the former actors, rigs, motions, abilities, and their tests.

Find the editable scene in [source_assets/creatures](../../source_assets/creatures/). Shared race rigs live under `races/<race>/base_race/`. Character variants live under `races/<race>/variants/`. Rig, weight, animate, and check deformation in the actual creature source open in the user's visible Blender window. Verify the file path in Blender MCP before starting. Never use a working copy or a background Blender session to edit the creature.

Default bipeds to approximately 1.8 m in Godot unless the user specifies another height. Set the height in Blender, apply the mesh and rig transforms, and measure the rest-pose mesh in the inherited Godot scene after reimport.

Follow the [GLB publishing workflow](../art/world-and-assets.md#publish-creature-and-equipment-glbs) for creature and carried equipment models. Keep the GLBs under `models/`, their runtime textures under `textures/`, their Godot materials under `materials/`, and one inherited `.tscn` per model at the package root. Keep the editable Blender scene, model inputs and authoring references with the matching owner in `source_assets`. Reimport the GLBs and verify the external material bindings.

For carried equipment, publish the authored socket as a bone-parented Blender Empty and attach the grip-rooted equipment scene beneath it at identity. Follow [Publish socketed equipment](../art/world-and-assets.md#publish-socketed-equipment) to verify the grip position, shaft direction, and roll after reimport.

Use the [combat authoring guide](../combat/combat-and-player.md#register-and-verify-a-creature) before registering a scene in [EnemyCatalog](../../game/script/catalogs/enemy_catalog.gd). Allocate the next unused persistent enemy ID. The Magus owns 57, so allocate 58 to the next new actor. Keep common behavior, effects, and resource types in their shared owners. Put creature-specific content with the creature scene and update its owning guide in the same change.

Name an actor inside a nested family folder `*_enemy.tscn` so Workbench lists it under **Enemies**. Keep the visual and equipment scenes beside it with their own names. Assign an authored ragdoll profile to the actor if it uses an explicit body graph. Keep that resource beside the actor and verify it through [Workbench's ragdoll preview](../workbench/workbench-and-data.md#preview-and-tune-an-enemy-ragdoll) and fatal hits in Training Ground.

Keep the creature's main skeleton under **Model** and socket equipment under that rig. [Workbench Bone Damage](../workbench/workbench-and-data.md#tune-melee-damage-by-bone) displays the supported joints on a front view of the actual model and saves their light and heavy damage overrides alongside the actor scene. Use recognizable anatomical names for the head, spine, forearms, hands, thighs, calves and feet, and verify that the expected dots appear after import.
