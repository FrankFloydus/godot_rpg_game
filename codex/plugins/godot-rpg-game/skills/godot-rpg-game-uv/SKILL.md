---
name: godot-rpg-game-uv
description: Design and verify godot_rpg_game UV layouts in Blender. Use for anatomical seams, unwrap repair, distorted or collapsed charts, regional texel density, UVPackmaster packing, and evaluating automatic seam or atlas methods.
---

# godot_rpg_game UV authoring

## Confirm the surface and output

Resolve the active Git root with `git rev-parse --show-toplevel` from the workspace. Read root `AGENTS.md` and `docs/art/uv-and-texture-authoring.md` there. Use the actual asset owner in `source_assets/`. Confirm the editable source in the user's visible Blender window, preserve unrelated unsaved edits, and use Blender MCP when connected. Check the asset only within the requested handoff or publishing scope.

Record the material's actual UV input, the intended atlas size and mips, whether maps must be preserved, and which topology and charts may change. Capture the user's reported view and comparable views with a square checker through the color UV set. Keep the approved source maps and face-corner UVs available before changing any layout that must preserve them.

Inspect the source topology and evaluated triangles. Use solid shading, face orientation, grazing views, and edge and vertex incidence to distinguish a hole, flipped face, overlapping geometry, UV collapse, and missing texture coverage. Keep intentional cavities and articulation gaps. When the task allows a local repair, preserve the surrounding silhouette, rim normals, skin weights, material assignments, and shape keys where present. Check the repaired outline and faces before unwrapping.

For a downloaded Tripo equipment mesh, follow the [equipment production workflow](../../../../../docs/art/equipment-production.md). Assess UVs after fitting and topology cleanup. Save usable maps and their original face-corner UVs before changing the layout. For an untextured mesh, check the final fitted mesh before handing its UVs to material authoring.

## Plan seams by anatomy

Start with understandable, paintable charts. Route cuts behind prominent forms, under creases, or in recessed surfaces. An eye socket can form a continuous depression in the face chart. A through-opening or handle may need a relief cut to make the chart unfoldable. Locate each proposed cut on the skinned mesh and check how it reads in representative poses.

| Region | Boneworn seam and chart lessons |
| --- | --- |
| Skull and orbits | Keep the visible forehead, brow, cheeks, orbital rims and floors connected where geometry permits. Put the main relief behind the side of the skull and give the rear cranium its own chart when needed. A tightened brow, collapsed nose wedge, or skewed orbital rim calls for local relaxation or a recessed relief path. Review both eyes and the nose-to-mouth transition together. |
| Jaw and teeth | Use the modeled bite edge and the inner jaw or recessed oral surface for changes in continuity. Review upper and lower teeth along their full curved bite edges, with both profiles and three-quarter views. Use independent arc-length working ribbons when straight strips help painting. Keep posterior crowns and roots tied to their physical edges when rebaking into the final UV. Frontal projection alone can repeat the incisors and smear side teeth. |
| Limbs, digits and feet | Open long bones on the inside or rear and align the chart with the shaft. Trace along the palmar side of fingers and the sole or medial foot. Keep the visible neck of a flared end attached where it unfolds cleanly. Split a cap when the checker pinches sharply around it. Inspect the skinning and shape across finger and foot joints. |
| Ribs, pelvis and closures | Follow inner rib arcs and keep the outer form continuous. Use front/back sheets or a curved lengthwise strip according to the shape. Give iliac crests, sacrum and repaired cap rims their own close-up checks from the side and underside. Add a relief cut in a recessed junction when one chart folds or leaves a broad area squeezed. |

Try a seam-based unwrap, then adjust the smallest affected chart or region. Use the helper methods in [unwrap methods and automation](references/unwrap-methods-and-automation.md) when a chart remains stretched or an automatic baseline might help. An automatic chart proposal still needs anatomically meaningful seams and independent checks before adoption.

## Check shape and density before packing

Use the same triangulated surface and pixel-space UV metric across candidates. Measure triangle directional stretch and linear texel density separately. Report area-weighted percentiles and visible outliers by region, especially the face, dental rows, iliac crests and repairs. A tiny square checker can mark high density, and a square checker that becomes a broad flat color can mark UV collapse, a low-density area, or the wrong UV input.

Budget density for the camera distance and asset purpose. The final Boneworn base had about **2.5×** the body's median linear density on the head and covered **73.2%** of one 4096² tile. Those are comparison results for that revision. Choose the budget for the current model from readability and map constraints. Refine or split a chart that fails locally before committing to a pack.

Pack with UVPackmaster 3 when available. Specify the target texture size, clearance in pixels, and chart rotation policy. Quarter turns suit axial bones and strips when they remain easy to paint. Disable normalization across intentionally different density groups and verify the resulting ratios. Use at least the clearance needed for valid dilation on both sides of each gap, compression and the mips in use. Match the user's requested tile and preserve existing shared or mirrored layouts only when the material and bake explicitly support them.

## Verify the actual delivery

- Check finite UVs, nonzero triangle area, orientation, usable border and inter-island gutter, and positive-area overlap both inside a chart and between charts. Touching along an edge is expected for adjacent triangles. Check all triangles in a unique atlas on the final export geometry, including triangles in recessed areas and small bone caps. Review the intended mip levels for bleeding.
- Capture matched checker views of the front, both profiles, three-quarter views and underside as applicable. Include the affected landmarks at the same camera and scale. The Boneworn corrections needed separate checks of the nasal-to-dental wedge and iliac crests. An acceptable whole-atlas statistic can conceal those failures.
- For an approved appearance, transfer unchanged faces by sampling the old UV at the same triangle barycentric location as each new texel and filter Base Color in linear light. Localize projection to changed surfaces and exclude opposite walls of thin cavities. Recompute tangent normals in the final basis or convert old tangent data through a common 3D frame. If the task includes painting, generating or baking maps, use `godot-rpg-game-textures` and the owning art guide.
- Read back the FBX or GLB when exporting. Verify face-corner UVs, the material UV channel and map roles, and the final triangulation even if the exporter reorders or duplicates seam vertices. For a runtime publish, follow `docs/decisions/0001-publish-glb-for-godot-runtime.md` and check the inherited Godot scene in Forward+.
- Record seam changes, atlas size, compared regions, measured results, known limits, and the screenshots or files actually verified. Keep the current asset contract in the owning art guide.
