# godot_rpg_game source assets

This directory holds editable art and its inputs. Keep the published Godot models, runtime textures, materials, `.uid` files, and `.import` settings under their owners in [`game/`](../game/). Publish through the [GLB workflow](../docs/art/world-and-assets.md#publish-creature-and-equipment-glbs).

## Shared rigs

Use the [rig library](rig_library/README.md) to choose a reusable template by creature family. Append the humanoid template for standard bipeds or the [Spider Rig and movement Actions](rig_library/arachnids/README.md) for eight-legged spiders. Fit the copy in the character's own source file. The Boneworn source remains the humanoid anatomy and weighting reference.

## Creature sources

Put each race under `creatures/races/<race>/`. Use `base_race/` for the shared body, rig, and textures. Give each character or creature variant its own folder under `variants/`. The folder name uses the catalogued race name **Boneworn**. The base Blender file retains its existing `boneworm_2.0.blend` filename.

| Source | Contents |
| --- | --- |
| [Boneworn base race](creatures/races/boneworn/base_race/) | Original weighted Boneworn Blender source, working textures, and the [FBX handoff](creatures/races/boneworn/base_race/handoff/) with its 4K maps. Keep the handoff files together so the FBXs resolve the diffuse. |
| [Magus variant](creatures/races/boneworn/variants/magus/) | Body and staff Blender files, original mesh exports, [reference views](creatures/races/boneworn/variants/magus/references/), and [Substance Painter inputs](creatures/races/boneworn/variants/magus/substance/). The A-pose FBX, its `.fbm` companion, and ID map belong together. |
| [Pre-reset creatures](archive/pre_reset/creatures/) | Archived editable rigs and source maps for the [reference roster](../game_enemy_roster_reference/MODEL_CATALOGUE.md). |

## Other sources

- [Player](player/) and [allies](allies/) hold their own rigs and working assets.
- [Equipment](equipment/) groups weapon family rigs, shields, and shared workspaces. [Items](items/) holds consumables and pickups.
- [Environments](environments/) holds location-owned assets, including Cinderhold and its merchants.
- [UI masters](ui/) holds the original generated [inventory artwork](ui/inventory/masters/), [title backdrop](ui/title/masters/), and [card frame](ui/cards/masters/). The game uses published copies in the corresponding scene or item package.

Keep `.blend`, `.spp`, bake meshes, and working maps with the asset owner. Put asset-specific images in that asset's `references/` folder and shared approved style examples in [texture_style_references](../texture_style_references/README.md). Packed Blender textures travel with the source. When keeping external texture files, use paths relative to the Blender file and move both together. Keep local recovery files separate from the published game.
