# UV and texture authoring

Before generating concepts, creature reference images or flat environment materials, choose the [image reference workflow](image-reference-workflow.md) for the deliverable.

Use this guide to repair a mesh, unwrap or repack a textured asset, or publish a new set of maps. Keep the rig and editable art with the owner in [`source_assets`](../../source_assets/README.md). Use the actual source open in the user's visible Blender window for edits and pose checks. Record the approved appearance, problem angles, output format, atlas resolution, maps, material slots, scale, and whether the task preserves the geometry or changes it. Follow the [world and assets guide](world-and-assets.md#publish-creature-and-equipment-glbs) for the Godot publish step.

Use the [dedicated UV skill](../../codex/plugins/godot-rpg-game/skills/godot-rpg-game-uv/SKILL.md) and [agent](../../codex/agents/custom/rpg_uv.toml) for seam placement, unwrapping, packing, or UV audit. Route texture synthesis, reprojection and material maps through the texture skill. The [unwrap research notes](../../codex/plugins/godot-rpg-game/skills/godot-rpg-game-uv/references/unwrap-methods-and-automation.md) describe candidate automation and measurable comparisons against approved manual layouts.

## Establish material style in asset concepts

Apply the [project texture skill](../../codex/plugins/godot-rpg-game/skills/godot-rpg-game-textures/SKILL.md) before generating or revising concepts that define an asset’s material appearance, including ImageGen inputs for Tripo. Anchor the material direction to the owner's primary [approved texture references](../../texture_style_references/README.md). Include the asset’s shape or fit references as needed. Pass the actual files to ImageGen in the intended order. Keep prompts short and say what each input governs. For multi-view sets, use the selected master view and the same relevant material references when generating each angle. Compare the views for matching construction, material palette, wear, framing, and lighting before handing them off.

For equipment, follow the [canonical style guide](equipment-texture-style.md) for the approved semi-painted realistic material, its source diffuse references, and scope-specific concept examples.

### Control generated surface detail

Exclude repeating crosshatch, grids, cellular patterns, hairline scribbles and all-over artificial micrograin by default. Keep the requested condition and finish, including an even surface for a clean or new asset. Add deliberate fine texture when the owner requests it. Let highlights follow the actual form and lighting. Keep any wear, oxidation, rivets and contact shading tied to the brief or the approved source.

1. Save the approved source image and use it to identify what the new edit must preserve. In an image revision, use the current image as the edit target and attach the relevant approved reference for the finish. Specify which unwanted pattern to remove and which material regions, edges and contacts to keep.
2. Restrict cleanup to affected areas. Remove the synthetic pattern with a localized edit to the source texture or current image. Restore the broad tonal transitions and retain medium-scale detail where the approved finish calls for it. Avoid global blur or blanket flattening. For PBR work, remove the unwanted pattern at its source before deriving the affected maps. Raise normal relief, local roughness or occlusion only where the material or geometry warrants it.
3. Compare before and after at the same 100% crop and at gameplay size. For maps, check the UV-aligned diffuse and the material on the actual mesh under matched camera, lighting and shader settings. Inspect the affected region and its boundaries for the requested finish, silhouette and any approved details. Confirm the unwanted pattern is gone and the maps carry the intended relief and material values.
4. Save the revised candidate separately from the approved version, together with the matched comparison views. Promote it once the owner approves the result. [Review and archive ImageGen candidates](#review-and-archive-imagegen-candidates)

## Paint surface relief in the diffuse or concept

Use the matching native Skyrim image as a visual reference for how a real material responds to light. Imagine the surface height and normals behind the original subject and reproduce their visual effects in the diffuse or concept. Show tight local occlusion where features meet or turn inward, small highlights where raised features catch light, subtle pigment variation and physical details such as split fibers, chipped grains or small pits. Keep quiet space where the material is continuous. For masonry, paint the shoulder and the recessed shadow as parts of the same chipped edge. For terrain, apply the same reasoning to clods, pebbles, grain and depressions.

Compare a matched native crop and the generated image at 100% and gameplay size. For a tile, check both borders and a 3 × 3 repeat with even overall illumination. Review the rendered height and light cues in the artwork itself. Deliver the requested diffuse or concept. Use the production map workflow for a separate request for map files.

## Review and archive ImageGen candidates

Before handing off a candidate, inspect it directly against the owner's approved primary references and the native fit views. Include a matching flat diffuse study when it is available or in scope. Inspect equivalent material regions at full resolution and matched magnification, then check grain, wear, and contact detail at gameplay size. Recheck affected areas after revisions. Use subagent approval only when the owner requests it.

Save every owner-approved checkpoint with the asset's authoring sources. Preserve all original output bytes and access to the exact input files in their approved location. Record the ordered input filenames and roles, verbatim prompt, submitted settings and tool or model information when available, SHA-256 hashes for inputs and outputs, and the owner decisions for those exact files. If independent reviews were requested, record their results too. ImageGen reruns are stochastic. Use the record to repeat the setup and the archived files to recover the exact approved result.

## Equipment materials for Tripo

Aim for the early-2010s game look with medium-scale diffuse variation, selective specular highlights, and shallow normal relief. Keep the degree of weathering in the brief. When the finish calls for oxidation or abrasion, place it where contact, exposure or recesses explain it. Keep requested fine pores and grain subdued. Use relevant local source textures when available through the [approved reference index](../../texture_style_references/README.md).

Where the design includes rivets, screw heads, minor incisions or wear, paint or bake those features into the underlying material. Give small rivets shallow relief in the normal map and paint tight contact ambient occlusion around them in the diffuse. Keep a clearly dark base and a restrained highlight that blend into the plate grain. Keep the plate geometry continuous through these rivets. Depict them in the concept as flush or low relief, with the original profile readable in every view. Use that rule in the Tripo handoff so those details stay out of the mesh. The concept shows how the material should read under its reference light. The actual texture maps still need to be authored or verified against the final UVs. Once a generated mesh exists, compare its silhouette against the concept and inspect it with texture disabled to catch raised hardware, grooves, or wear the generator turned into geometry.

## Repair the surface before unwrapping

1. Inspect the reported area with a neutral solid material, face orientation, the UV checker, and the final textures. Compare these views from the front and at a grazing angle. An apparent hole can come from missing faces, an alpha or culling setting, collapsed UVs, or shading normals. Determine the cause before filling anything.
2. Record the evaluated and source mesh where they differ. Keep corner UVs, normals, material assignments, skin weights and shape-key support in scope. Use edge incidence and vertex fans to identify the actual boundaries. Look for zero-area faces, inconsistent winding, duplicate shells and new intersections. Distinguish a missing interior patch from an intended eye socket, mouth cavity, robe opening or gap between bones.
3. Stitch compatible rims or patch a confirmed hole locally. Preserve the surrounding contour and give the patch enough interior edges to follow curvature. Match the retained rim winding and derive the new corner normals from the adjacent smooth surface where it should shade continuously. Check both sides of the rim under raking light. Keep deliberate creases and the jaw and other articulation gaps visible in pose.
4. Check the original rig, weights, silhouette and relevant landmarks after the repair. Re-audit the final triangulation before the final bake. Preserve the old texture and its face-corner correspondence as inputs if the approved appearance will be transferred.

## Cut charts along anatomy

| Surface | Authoring decision |
| --- | --- |
| Face and eye sockets | Preserve a continuous paintable chart across the forehead, cheeks, brow, orbital rims and floors when possible. Put the main skull cut behind the lateral skull and keep the rear cranium in its own chart. Check the nose bridge and alae after opening the chart. Route relief cuts through a recessed area if folds still pinch. |
| Jaw and mouth | Follow the bite edge, inner mandible or recessed oral surface. Open any through-passage that prevents the chart becoming a simple disk. Keep visible upper and lower tooth rows traceable around the full curve of the jaw. |
| Long bones, digits and feet | Choose a medial or rear lengthwise seam and follow the shaft axis. Use the palmar or inside surface on digits and the sole or medial side of feet. Check flared ends and small caps locally before splitting them. |
| Ribs, pelvic crests and plates | Follow the inner rib arc. Use front/back sheets or a curved strip as the form permits. Keep broad outer bone surfaces paintable. Split at a recessed junction when one chart folds or leaves a broad low-density area. |

## Check density and pack

- Apply a square checker through the **actual color UV layer**. Check the nose-to-teeth wedge and the side teeth together. Inspect eyes, ribs, sacrum, iliac crests, the sides of limbs, fingers, feet and repaired patches from angles that expose them. A face that averages to one color may be sampling a single texel or the wrong UV channel.
- Measure density and distortion separately. For world-space triangle area `A3D`, normalized UV area `AUV`, and map size `W × H`, `sqrt(AUV × W × H / A3D)` gives linear texel density in texels per scene unit. The ratio of largest to smallest singular value of the triangle's map into **pixel space** measures directional stretch. Compare area-weighted percentiles and the weakest visible faces per region. A square checker can be uniformly tiny or blurry despite low distortion.
- Give high-visibility regions an intentional density budget. At unchanged UVs, 4096 doubles linear density and quadruples texel count over 2048. A better chart can recover density where an entire surface was compressed. Build a native-resolution bake from the approved art and authored relief fields.
- Fix local chart shape and density before packing. Use UVPackmaster 3 when available and set the target map size and pixel margin. Quarter-turn rotations can improve spacing while preserving a useful axial layout. Retain the relative head/body scale. Choose gutters for dilation, mipmaps, and the expected texture compression. Bake the gutter from each island's valid surface color, scalar data or tangent-space vectors. Check that the coverage gains did not increase visible stretch, overlap, or bleeding. [UVPackmaster pixel margins](https://uvpackmaster.com/doc3/blender/latest/20-packing-functionalities/30-pixel-margin/)
- Audit finite coordinates, positive triangle area, orientation, unique-atlas overlap, usable gutters and export UV-set order. Recheck actual seams with the checker at the release resolution. The `3d-asset-pipeline` skill's `scripts/audit_uv.py` can measure the active Blender mesh and named face regions in Object Mode. If modifiers change the export, run an equivalent check on the evaluated geometry.

## Paint the dental arches and cavities

Use separate working ribbons for upper and lower teeth. Trace each modeled bite edge, use cumulative arc length along it, and measure root height from that curved edge. Place incisors, canines and lateral crowns against their positions on the mesh. Keep their family resemblance while varying crown width, contour and wear. A frontal projection can duplicate center teeth or stretch the outer ones. Review the crown count and width head-on, from both profiles, and at three-quarter angles.

Keep the final chart area close to the shape it needs. A straight or relaxed ribbon makes painting easier, and its result can be baked into the main face chart. Preserve equal local scale along the front-to-side transition. Add taper where the last crowns meet bone. Use subtly darker roots and interstices, keep the enamel in the same color family as the skull, and put alveolar ridges around both upper and lower rows into the relief. In the eye sockets and nose, keep the interior readable through graded value, material variation, and geometry. Inspect closure patches for detached black triangles, pale spots, and seams before grading the cavity.

## Make a localized texture correction

Start from the exact selected diffuse revision. Capture the issue in Blender from a fixed angle and identify the visible surfaces to repair. Make an edit mask for the requested area and its affected gutters. Use separate protection masks for approved details next to the repair, such as a highlight, fastener or crease. Derive these masks from the actual surface or atlas before comparing results. Composite the local correction into the selected texture, then check the repaired surface and the nearby features with the same camera and light.

For rolled borders, inspect the exterior highlight and the return from a low grazing angle and directly from underneath. Use Blender raycasts to identify the faces under the defect. A material or paint zone can span the outer lip and the return. Use face orientation and the actual ridge to constrain the edit, and include the lateral continuation of the roll in the review.

Use the [texture patch check](../../tools/art/check_texture_patch.py) on the candidate before saving it in the source. It checks every color channel and the alpha in matching 8-bit PNGs. Use an 8-bit grayscale PNG for each mask, with nonzero pixels indicating the named region. Mark each separate surface expected to change with its own `--require` mask when there are multiple affected areas.

~~~powershell
python tools/art/check_texture_patch.py before.png revised.png --allowed edit_mask.png --protect keep_details.png --require issue_mask.png
~~~

A successful check means actual pixels changed in the requested region and the rest of the map and all protection masks match the selected diffuse exactly. The check emits JSON for the handoff. Inspect the new paint, edge transitions, and retained detail on the model.

## Transfer approved color and rebuild relief

1. Keep a stable correspondence between the approved and final surfaces. For unchanged triangles, rasterize the **new** UVs and sample the **old** UVs at matched barycentric positions. Average color in linear light and encode the resulting Base Color as sRGB. For changed faces use localized projection, masks, and matching surface features. Assign new caps their own continuous bone or interior treatment with a controlled fade at the rim. Avoid reading from the opposite side of a thin shell or bleeding a nearby tooth into a cap. On rolled edges and recesses, fade the reference projection inside valid silhouette coverage and fill exposed areas with a continuous material. Extending the nearest silhouette pixels across those surfaces can produce bands that resemble UV stretch. Compare a solid view, the UV checker and the unlit diffuse at the same framing. Compare original and rebuilt appearances under the same light before adjusting tone.
2. Rebuild the desired surface relief in 3D or bone-local coordinates. Use tooth ridges, upper and lower alveolar roots, and fine irregular cranial sutures in their anatomical locations. Run pores across the body and skull with varied size, spacing and depth. Mix broad weathering, irregular medium pores and sparse fine pores. Reduce pore strength on enamel and vary directional grain along ribs and shafts. Check at close view and gameplay distance so a pore pattern reads as material detail without turning into evenly spaced dots.
3. Bake the normal in the final triangulated mesh's tangent basis. Use the renderer's tangent handedness across UV splits. For transfer from an old tangent normal, decode through its old frame to a common 3D frame and re-encode through the new frame. Rotating or mirroring the image independently changes the direction of its relief. Read the resulting normal as linear data using the destination's normal-map input. For the Boneworn base use OpenGL `+Y` and verify the same convention in the receiving tool. Pad each normal chart using vectors in its own tangent frame. Sample paired sides of smooth seams in the same 3D frame when comparing seam lighting. [Blender bake and margin settings](https://docs.blender.org/manual/nb/4.5/render/cycles/baking.html) · [MikkTSpace contract](https://github.com/mmikk/MikkTSpace/blob/master/mikktspace.h) · [Godot normal maps](https://docs.godotengine.org/en/4.7/tutorials/3d/standard_material_3d.html#normal-map)

| Map | Decision and check |
| --- | --- |
| Base Color | Use sRGB for material color, weathering and deliberate pigment. Keep precisely placed surface cues independent of a single directional light or a specular highlight. Compare the three approved ivory variants in identical views and exposure. |
| Normal | Use linear tangent-space data for surface direction. Hold color and roughness fixed, toggle the normal input and move a grazing light over the repair seams, teeth, sutures, ribs and pelvis. Verify that bumps and depressions face the intended way. |
| Roughness and Metallic | Treat channels as linear data. Roughness changes highlight spread. Compare a map against a uniform scalar with normals, light and exposure fixed, then check the matte result under normal gameplay lighting. Legacy glossiness and specular intensity are separate concepts. Confirm the legacy material's actual inputs before adapting its reference. |
| Ambient Occlusion | If the material supplies a baked AO channel, use linear data for local occlusion. Bind it under the destination's AO settings and avoid painting the same full occlusion into Base Color. Confirm the actual channel mapping when using a packed ORM map. [Godot material inputs and ORM](https://docs.godotengine.org/en/4.7/tutorials/3d/standard_material_3d.html) |

## Generate maps from a diffuse in Blender

Use [RPG Diffuse Maps](../../dependencies/blender/rpg_diffuse_maps/README.md) when a saved Blender asset already has one UV-aligned diffuse. Open **Diffuse Maps** in the 3D View sidebar and select **Generate Maps**. Tune the bands of normal detail, roughness levels and curve, and height. Roughness levels and curve update on the mesh while dragging. Image filters use a responsive lower-resolution preview and update at the selected resolution after a pause. Use **Mesh Bake** for self-occlusion or **Mesh + Cavity** to add image-derived cavities.

Use metallic 0 for bone, leather, cloth and stone. On mixed materials inspect the material boundaries and use a UV-aligned mask or a checked color selection to isolate exposed metal. Fit **Studio Lighting** to the mesh and compare the normal, roughness, metallic and AO one at a time with the preview toggles. Check relief and roughness under a grazing light, especially where painted pigment or shadows could be mistaken for height. Use **Open Full Map** to review seams and mask edges at output resolution.

Save linear PNGs below the asset's `.blend`. The add-on writes OpenGL `+Y` normals for Blender and Godot. Save optional height if the receiver needs it. For packed ORM, verify that R stores AO, G stores roughness, and B stores the same metallic mask as the standalone file. [Khronos material map semantics](https://registry.khronos.org/glTF/specs/2.0/glTF-2.0.html#materials)

## Refine maps in Substance 3D Painter

Use [RPG Painter Bridge](../../dependencies/substance_painter/README.md) to send one saved mesh and atlas from Blender to a reusable Painter project. Author above **Blender Base** so generated starting maps can be refreshed separately from the paint layers. Inspect the returned Base Color and OpenGL `+Y` normal on the same UVs with **Load Painter Preview**. Apply the approved versioned return to the Blender material before publishing to Godot.

## Boneworn deliverables and evidence

| Owner | Published contract |
| --- | --- |
| [Boneworn base race](../../source_assets/creatures/races/boneworn/base_race/boneworm_2.0.blend) | The three ivory palettes share one `AtlasUV` and one material slot per palette. The [handoff](../../source_assets/creatures/races/boneworn/base_race/handoff/) contains yellow, pale, and olive 4096 × 4096 Base Color maps and one shared 4096 × 4096 `+Y` normal. The source material uses scalar roughness 1, specular 0, and metallic 0. Roughness experiments and earlier 2K studies were working passes. The handoff has no standalone roughness or AO map. |
| [Magus variant](../../source_assets/creatures/races/boneworn/variants/magus/) | The active creature has its own UV0, body diffuse and runtime normal. Keep these paired with the [Magus material](../../game/scenes/enemies/boneworn/magus/materials/boneworn_magus.tres). The [Substance inputs](../../source_assets/creatures/races/boneworn/variants/magus/substance/) include the skinned A-pose FBX and 4K cloth/bone ID map. Regenerate the ID map after a UV change and retain matching padding and UV set. The staff has a separate [material](../../game/scenes/enemies/boneworn/magus/materials/necro_staff.tres) and diffuse. |

The published base-race UV pass covered **73.2%** of one tile. It had zero interior overlaps and no flipped or zero-area UV triangles. The head received about **2.5×** the body's median linear density. Local checker and density reviews drove the separate nasal-to-dental and iliac-crest corrections. The repaired cap rim normals continued the adjoining smooth surface. The shared normal includes tooth and alveolar relief, sutures, and pores across the full skeleton. These are measurements from that mesh and UV revision. Recheck the affected regions after geometry, proportion, or UV changes. The [model catalogue](model-catalogue.md#enemy-sources-in-progress) identifies the release and the variants.

## Verify files and publish

- Compare front, profile, three-quarter, and underside close-ups using the checker, neutral material, diffuse, and the final normal. Include the same fixed framing and lighting across variants. Inspect expected mip levels for seams and contrast. Capture the problem angles in the actual edited asset.
- Stage the model and maps together. Record exact filenames, resolution, color-space role, material channels, UV set, axes, rest height, pose and skeleton count as applicable. Read back the FBX or GLB. Check the actual UV corner data, the orientation and scale, the material assignments and texture paths, and an intended pose when the file is skinned. Exporters can split or reorder vertices at seams. Compare corners and attributes on the same triangles when indices differ.
- Keep the base-race mesh-only FBX and skinned FBX distinct. The skinned handoff contains the bind pose and 65 deform bones. Both have a relative diffuse beside them and share the UV layout. Keep the four 4K maps with the handoff and check the package from an isolated path. [Base-race export settings](world-and-assets.md#boneworn-base-skeleton-rig)
- For a game asset, export the checked-in GLB and publish its textures, exact external `.tres` bindings and `.import` settings under the runtime owner. Reimport with Blender import disabled. Verify the actual inherited scene in Forward+ for material and normal appearance, scale, facing, and any deformation, clips or sockets involved. Record source inspection, file read-back, and Godot checks according to what actually ran. The base-race FBX handoff is an authoring package. The Magus GLB is the active runtime model. [GLB publishing workflow](world-and-assets.md#publish-creature-and-equipment-glbs)
