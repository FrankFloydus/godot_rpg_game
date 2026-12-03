---
name: godot-rpg-game-blender-animation
description: Author or review original godot_rpg_game Blender character Actions, key poses, locomotion, hand and prop grips, cloth motion, hit reactions, staggers, and casts. Use when editing a live rig or publishing animation to the Godot model.
---

# godot_rpg_game Blender animation

Find the godot_rpg_game checkout with `git rev-parse --show-toplevel` and confirm it contains `game/project.godot`. When this skill is loaded from the plugin cache, resolve `docs/` and `source_assets/` links from that checkout and `references/` from the skill folder.

## Work in the live source

- Confirm the actual editable scene, active armature, Action and slot in the user's visible Blender window. Use Blender MCP when connected. Protect unsaved work before opening another file. Make changes and check poses in the visible source under `source_assets`.
- Use the user's normal profile and enabled add-ons for every Blender 4.2 launch, including previews and verification. Keep the scene and preferences safe while generating temporary outputs.
- Match the deliverable. Pose-only, stepped blocking, and Blender review end with the named Action available in the visible scene. Publish to Godot when the request includes integration. Preserve approved actions, bind transforms, attachments, and runtime identifiers unless the user asks to change them. For motion clips, read [posing and verification](references/posing-and-verification.md).
- For an eight-legged spider with the shared rig, start from `Walk_Slow_Loop` or `Run_Loop` in the [spider library](../../../../../source_assets/rig_library/arachnids/README.md). Check ground contact and stride after fitting, and keep the duplicate final pose outside the repeating playback range.
- Read [humanoid rigging](../../../../../docs/art/humanoid-rigging.md) when a deformation problem involves pivots, controls, weights, IK/FK, or grips. Read [combat and player](../../../../../docs/combat/combat-and-player.md) when motion must meet a cast, hit, stun, or locomotion contract. Keep exact asset-specific details in those guides and [world and assets](../../../../../docs/art/world-and-assets.md).

## Block, refine, and check

1. Identify the readable decisions of the action and their intended times in seconds. Block the main poses in the Action Editor. Check contact, balance, silhouette and prop placement before adding in-betweens. Honor the requested blocking style and key count if the user wants to inspect the poses first. [Blender Action Editor](https://docs.blender.org/manual/en/4.5/editors/dope_sheet/modes/action.html)
2. Refine the moving intervals in the Graph Editor, following the character's weight and the progress of the action. Inspect evaluated feet, hands, props and cloth at contact, between keys, and across the loop or next-clip boundary. Check motion at normal speed and scrub problem frames from front, side, and three-quarter views. Use references for motion principles and author an original performance.
3. If publishing, export to the owning GLB and verify the imported animation at matching times. Preserve intended loop names, skeleton paths and socket frames. Confirm the runtime actually selects the revised clip and that its timing matches gameplay. Use Forward+ for visual acceptance. For visible automation use a script fixture or append `-- --test-no-mouse-capture` to a direct launch. Drive checks with synthetic input while leaving the user's desktop pointer free. [GLB publishing](../../../../../docs/art/world-and-assets.md#publish-creature-and-equipment-glbs) · [Engineering and verification](../../../../../docs/project/engineering-and-verification.md)
