# Historical stone photo benchmarks

These earlier photo-based tests are retained for comparison. The current [native Skyrim workflow](../image-reference-workflow.md#natural-surface-textures) governs new stone and terrain work, with [diffuse and concept relief checks](../uv-and-texture-authoring.md#paint-surface-relief-in-the-diffuse-or-concept) for the appearance of relief and local light.

Use the photographic diffuse for the build, physical surface and feature scale. Use the paired in-game diffuse only to judge painted values and local light. Match actual features such as open joints, fractured surfaces or a rounded edge. Preserve an even-light view and the physical period of each original scan. Compare at full resolution, at 256 px and in a 3 × 3 repeat.

| Study | Photo-derived diffuse | Physical period | In-game finish comparator |
| --- | --- | --- | --- |
| Dressed wall blocks | [Stone Block Wall](https://polyhaven.com/a/stone_block_wall), Amal Kumar | 2.1 m | `textures/architecture/whiterun/wrstoneblocks01.dds` |
| Irregular rubble wall | [Stone Wall](https://polyhaven.com/a/stone_wall), Charlotte Baglioni and Dario Barresi | 2.0 m | `textures/architecture/farmhouse/stonewall01.dds` |
| Rough stone slabs | [Rock Tile Floor](https://polyhaven.com/a/rock_tile_floor), Charlotte Baglioni | 2.0 m | `textures/architecture/markarth/mrktileslates01.dds` |

Use the 2K PNG Diffuse from each [CC0 collection](https://polyhaven.com/license). Decode the photo in sRGB. For the image-generation test, resize the original to 1536 × 1536 RGB with Lanczos, keeping its photographed color. Pass that image as the edit target and attach the corresponding local Skyrim PNG as the finish comparator. The [texture manifest](skyrim-textures.csv) contains the location and native checksum of the Skyrim input. Keep the node report, input snapshots and output files for each case.

For a material authored in Blender from a licensed scan, reuse its registered height and contact information only when it preserves the photographed stone. Read the resulting diffuse without scene lighting before comparing it to the native style. Check the texture by shifting the camera across the repeat as well as by laying out nine copies of the final image. Those are technical checks of the repeat; the material still needs the separate visual comparison.
