# Shared assets and components agent guide

Applies to the [shared directory](../../game/shared/).

Read [World and assets](../art/world-and-assets.md) and check the [model catalogue](../art/model-catalogue.md) for the published model and scene that uses it. Weapon and enemy runtime contracts are in [Combat and player](../combat/combat-and-player.md).

Use this tree for assets and components with several owners. Give owner-specific files a home beside the scene that uses them. Maintain one published asset for shared consumers. Keep the editable Blender scene in the matching [source_assets](../../source_assets/) category.

- Edit the source and re-export the runtime asset together. Keep paths, scene roots, skeleton and marker names, grip positions, and texture bindings stable unless the consumer changes in the same task. Preserve unrelated work in any open Blender scene.
- For an enemy rig, keep the offline Blender source, published GLB, inherited scene, materials, native Godot motion library, and roster portrait in sync. The scene may override imported clips with the native library. See the [GLB publishing workflow](../art/world-and-assets.md#publish-creature-and-equipment-glbs).
- Preview the imported game asset. Check sampled texture variation, UV coverage, proportions, and mesh connections from front and side. Inspect animated models through windup, contact, and recovery. Keep opaque materials at roughness `1.0` and specular `0.0`.
- The [Natural Expeditions material palette](../world/natural-expeditions-materials.md) owns the source maps and triplanar tuning for the cave, fen, and canyon. Verify transitions at player eye height and retain the import metadata for mipmaps and linear normal maps.
- Ship the published assets and their runtime dependencies. Keep editable Blender files in `source_assets` and track Godot import settings and UIDs with the published files. Leave generated `.godot/` caches and export temp files out of source control.
- Author sound cues through [Sound Catalogue](../../game/shared/audio/sound_catalogue.tres). Verify the intended runtime event and its variant or fallback before changing adjacent playback logic. Use the runtime scene for particles or receivers rather than replacing a working scene with a single rendered mesh.
- For every addition, change, or removal, update the [model catalogue](../art/model-catalogue.md) for affected models and [World and assets](../art/world-and-assets.md) when ownership, import, or verification changes. Record the runtime validation that actually ran.
