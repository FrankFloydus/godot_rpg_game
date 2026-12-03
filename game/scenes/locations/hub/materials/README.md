# Cinderhold materials

Each material lives at `<material>/<material>.tres`. Its aligned PNG maps live in `diffuse/`, `normal/`, `roughness/`, `ao/` and `metallic/` inside the same folder. A file name follows `<material>_<role>.png`. Use the material resource path in the external-material binding of the importing Blender scene or GLB.

The [material recipes](recipes.json) define the diffuse source and map settings. Put an approved new stone diffuse in its material's `diffuse/` folder, then run `python tools/art/build_cinderhold_materials.py --material <material>` from the repository root. The builder uses the RPG Diffuse Maps math and export modules, keeps PNG diffuse bytes intact, and generates OpenGL normals and linear data maps. Reimport changed assets in Godot.

The refuge stone recipes repeat with UV scale one because the exported architecture already encodes 2.2 metres per tile. The floor is one quad. Keep the four stone materials dielectric. The original diffuse supplies local contact shadow, mineral color and exposed edges. Use each recipe's restrained normal and roughness to support that detail under moving light.

| Surface | Reference and finish |
| --- | --- |
| Flagstone | Skyrim's `stonefloor01` for uneven, walkable stone sizes. Use broad faces, broken seams, and shallow worn lips. The floor has the roughest finish and a shallow medium-frequency normal. |
| Walls | Imperial dungeon `impwall03` and Nordic `ridgedstonewall01` for quiet rubble courses. Use short shadowed joins, mixed sizes, and localized fractured shoulders. The wall has a more pronounced mid-scale normal than the floor. |
| Vaults | `wrcitywall01`, found on a native dungeon arch, for laid courses. Keep the periodic charcoal diffuse in a narrow tonal range so the eye follows the ribs. Check for bright repeated patches across multiple bays from the ground. |
| Piers, ribs and trim | `mrkcolm01` and `ridgedstone08` for cut stone. Use broad, subdued faces and sparse chipped lips. The normal stays shallow to keep the stone distinct from masonry. |

Use the installed Skyrim textures as visual references for original tiles. Inspect a 3 × 3 repeat and a native-resolution crop before publishing. Compare the same camera and light with the previous material in Godot. Reload the external maps in the open Blender source after replacing them on disk.

The wrought iron recipe uses the original forged iron diffuse. Constant-metalness recipes use a scalar in Godot and also publish the matching linear map. Leaded glass uses its authored window pattern as a binary metallic mask, with metallic outlines and dielectric panes.
