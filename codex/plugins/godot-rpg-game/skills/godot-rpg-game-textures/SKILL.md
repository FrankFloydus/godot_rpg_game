---
name: godot-rpg-game-textures
description: Author and validate godot_rpg_game texture atlases and material maps. Use for texture reference selection, preserving an approved appearance on revised UVs, native-resolution baking, and Blender-to-Godot texture handoffs.
---

# godot_rpg_game textures and UVs

## Locate the project and source

Run `git rev-parse --show-toplevel` from the active godot_rpg_game workspace. If the task started elsewhere, use `git -C "<known workspace path>" rev-parse --show-toplevel`. Resolve repository paths below from that Git root, including when this skill is loaded from a plugin cache or a repository shim. Confirm the root contains `game/project.godot`, `source_assets/`, and `docs/art/uv-and-texture-authoring.md`.

Read root `AGENTS.md`, `docs/art/uv-and-texture-authoring.md`, and `texture_style_references/README.md`. Consult `docs/art/model-catalogue.md` for current source and published asset paths. Read `docs/art/world-and-assets.md` if publishing a runtime asset or changing a material, socket, or import contract.

Use `$godot-rpg-game-uv` for primary seam placement, layout, and packing. Coordinate revisions through the same asset owner when a new layout needs texture reprojection.

Work on the actual editable source owned by the asset in `source_assets/`. Confirm the file is open in the user's visible Blender window, protect unrelated unsaved edits, and use Blender MCP when connected. Perform edits and visual comparisons in that scene. Identify the approved appearance, reported region, UV set, resolution, materials, maps, format and expected geometry or rig changes before choosing a workflow.

## Use the approved images

Inspect applicable image attachments from the user and look for the owning asset's views, checker or UV layout, source maps, and approved textures. On each texture generation or revision, inspect `texture_style_references/` if available. Use the actual files relevant to the surface, such as bone, cloth, leather, wood, stone, or metal. The directory can contain just its README.

For ImageGen, attach the relevant approved style images and asset-specific references as actual image inputs. Pass resolved absolute file paths through `referenced_image_paths` when the images are available locally. Identify the role of each input in the prompt. Include the current image as the edit target for a revision and state which areas and features to preserve. When the user asks to retain the appearance, use the approved maps as the source for transfer. Generation can supply new material detail where the request calls for it.

## Follow the matching workflow

- **Repair or unwrap.** Diagnose the reported surface with neutral shading, face orientation, a square checker through the actual color UV layer, and matched grazing views. Use edge incidence and vertex fans to identify a real hole or other topology defect. Preserve intended openings, rim shading, corner attributes, shape keys and weights. Keep the visible face and orbital rims and floors together where practical. Route relief cuts through recessed anatomy, and use the actual curved bite edges for both dental rows.
- **Refine and pack.** Measure stretch separately from texel density in pixel space on the actual evaluated triangles. Inspect area-weighted percentiles and the weakest visible regions. Keep intentionally prioritized surfaces at their chosen relative density. Refine chart shape before packing. Use UVPackmaster 3 when available at the target map size and set a pixel gutter for the bake, filtering and mips. An equivalent local packer and numeric checks can carry out the workflow without a separately installed skill.
- **Preserve approved color.** Capture old UVs per face corner and keep the original maps available. Rasterize the new UV triangles and sample the matching old UVs through shared barycentric coordinates. Filter or average Base Color in linear light and encode sRGB output. For changed faces, use localized projection or anatomy-aligned painting with masks and continuous patch transitions. Compare original and new surfaces under identical conditions before any optional regrade.
- **Paint and bake.** Keep authoring features tied to geometry, such as arc-length dental ribbons, graded cavities, and relief for crowns, alveolar ridges, sutures and varied pores. Bake at the requested native resolution against the final exported triangulation. Transfer a tangent normal through a common 3D frame before expressing it in the new tangent basis. Use each island's valid surface data for gutter dilation, including its own tangent vectors for normals. Follow the project guide for map color spaces, material inputs and the Boneworn base `+Y` normal convention.

## Verify the deliverable

- Check finite UVs, triangle area and orientation, positive-area overlap within and between islands, density, gutter clearance, and the final UV-set order. Recheck the rendered or exported triangulation when modifiers or export settings change it.
- Compare checker, neutral material, diffuse, and normal lighting in matching front, profile, three-quarter, underside, and reported close-up views as applicable. Inspect the intended mips and sample matching surface points when transferring approved color. Compare tangent-normal seams in a common frame. Capture the issue and the revised result on the actual edited asset.
- Read back the FBX or GLB with its accompanying maps. Verify geometry and UVs by triangle corner, scale, facing, material slots and references, map dimensions and color-space roles, and bind or pose data if skinned. Keep a mesh-only handoff distinct from a skinned one. Retain the requested map set and owner paths.
- For a runtime publish, put the GLB and paired textures, external material bindings, and import sidecars with the runtime owner under `game/`. Keep direct Blender import disabled. Reimport and check the inherited scene in Forward+ when the task affects runtime. Record the relevant changes, filenames and checks actually done in the owning art guide or catalogue.
