# Material reference parity

- **Owner** — Project art pipeline, with separate reference, node and review work.
- **Status** — Active.
- **Task** — Validate close visual parity with the project's Skyrim-era reference collection across the material families used for generated original game assets.

The [laptop handoff](2026-12-03-material-parity-handoff.md) lists the evidence package, first-run steps, open cases and continuation prompt.

## Outcome and baseline

An original asset should show a reference-comparable diffuse at full resolution and normal viewing scale. Earlier steel edits kept a cellular motif from the edit target and rendered scratches as clean incisions. Two fresh steel samples largely removed the old motif and showed cooler metal and localized rub. At close range, their fittings, elongated scratch accents and bright seams still call for review. The previous request passed about 3,000 words of overlapping style and project instructions before the image roles. The current workflow sends a compact visual brief and explicit image roles as one prompt.

## Scope and dependencies

Use the [texture skill](../../../codex/plugins/godot-rpg-game/skills/godot-rpg-game-textures/SKILL.md), the [material generation brief](../../art/material-generation-brief.md), and the [local reference library](../../art/skyrim-reference-library.md). Code lives in the [Blender add-on](../../../dependencies/blender/ai_pipeline_workflow/README.md). Keep generated designs original. Native Skyrim PNGs are local Git-ignored reference files hydrated from the user's installation. A benchmark run keeps its inputs and outputs in its report folder. The editable game asset and the visible Blender session are separate from benchmark fixtures.

## Milestones

| Milestone | Owner and scope | Observable acceptance | State and evidence |
| --- | --- | --- | --- |
| Compact visual brief and exact inputs | Blender node and reference resolver | One submitted prompt contains the request and numbered image roles. Presets select the intended source and retain its role and hash. | Implemented. Confirm using the saved prompt and PNGs from the actual run. |
| Core sweep | [Core cases](../../art/references/material-benchmark-cases.json) and [refinements](../../art/references/material-benchmark-refinements.json) | Compare steel, leather, cloth, wood, bone, chitin, compact soil and masonry. | 8 of 8 core cases produced a PNG. Several materials still need a corrected sample. |
| Remaining material families | [Secondary cases](../../art/references/material-benchmark-secondary-cases.json) and actual subjects in the local catalog | Compare the additional metal, organic, prop and terrain materials. | 17 of 20 produced a PNG on the first run. A second run produced the gem, paper and roofing images. The 28 cases cover the initial baseline. The catalog also has additional material and reference groups to review. |
| Transfer after sample acceptance | Separate item, creature, environment and surface cases per material or reference family | The supervisor checks at least ten independently generated and distinct subjects, then the owner reviews the board and original PNGs. | The [leather transfer suite](../../art/references/material-benchmark-transfer-leather.json) produced 10 distinct subjects over four recorded runs. A first glove inherited decorative shapes and was replaced using an undecorated reference crop. The ten-image review package contains unchanged original PNGs, a numbered board, matched-size crops and provenance. Some faces still show over-uniform grain, especially the vest and the field satchel. Owner review pending. |

## Status by sample

| State | Samples |
| --- | --- |
| Close in the first visual comparison | Matte brown leather on a shoulder, dark woven cloth, compact brown soil, Reach ground moss, warm cast bronze on the third bowl trial, dark oxidized iron on a worn torso harness, and a periodic glacier specimen. The owner accepted the glabrous skin direction. These advance to transfer checks. |
| Material or seam correction in progress | Steel plate on worn armor, wood beyond the staff, multiple native construction stone types, non-glacial ice, glazed ceramic and different creature skin types. |
| Needs a confirmed matched review or revision | Bone, chitin, fur, dragon scale, bottle glass, cut gem, parchment, snow, weathered timber tile, pine bark, sand/gravel, mud, forest floor, volcanic ash, natural rock, lime plaster and slate roofing. |

All six assigned agents continue through the remaining samples. When an agent reports a candidate, the supervisor reviews the paired native evidence and returns the specific corrections when it falls short. After a successful sample, run at least ten new cases for its material or reference family. Use different objects, creature subjects, structures or natural compositions, as appropriate to the family. For a concept use a separate orthographic PNG per subject. For a flat surface compare distinct tileable samples in a 3 × 3 repeat. Record each case's prompt, ordered input hashes, report and any edit. Show the owner a numbered review board and the original files. Keep the lot awaiting owner review until it has been checked.

### Latest node comparisons

| Family | Verified progress | Next comparison |
| --- | --- | --- |
| Unglazed terracotta | Four of the first ten live subjects passed the visual reviews. A new front-on U-section follows the exact original Blender guide and native Clay Brick crop. The first corrected PNG came back transparent. A repeat with explicit opacity was fully opaque, with the brightest perimeter pixel at RGB 1 of 255. | Keep the art and the raw file checks separate. Review the other five flagged subjects with the original orthographic guides. |
| Turned wood | Ten distinct subjects pass the internal material review at 1:1 and 256 px. The baluster uses separate `firewood01` crops for sawn and lengthwise grain. The coffer rerun uses the quiet native cabinet crop from `furniturehighchest01.dds` `(77, 264, 144, 333)` and removes the artificial raised curls while retaining the front contour and fitting contacts. Five original PNGs have transparency and the eave shows a slight side reveal. | Present the ten-image board and original PNGs for owner review. Qualify backdrop and camera on the subset destined for Tripo. |
| Thickened dry skin | All three dry-contact transfers now pass the material review. The latest palm uses Hagraven arm diffuse crop `(1192, 772, 1360, 1000)` as the sole pigment input. The Giant palm crop `(862, 1478, 1032, 1625)` is held out. The compressions stay part of one skin at 100% and read quietly at 256 px. | Check seven more distinct subjects. Weight pigment sharing by anatomy and keep a second swatch for a distinct region. |
| Skin with sparse hair | The first live candidate reads as skin at gameplay size but shows long, nearly continuous hair bands at 100%. A second run removes the bands using a smaller Giant crop `(1672, 750, 1786, 860)`. Its sparse hair reads as soft marks and the chest gains an unrelated scar. | Keep short hair discernible in separate directed clusters and keep the requested intact skin on the torso. |
| Chitin | The pill beetle face-only revision used the previous original shape and the native Chaurus shell crop `(323, 1278, 677, 1468)`. It removed the pale mineral-like chips and kept the overlaps and pose recognizable. At 100% the faces have long parallel bands with fine swirl marks. | Shorten the arcs irregularly and leave quiet faces between small groups of true organic surface marks. |
| Bone | The R2 ossuary hound passed the visual comparison with native `deerskull`, `mammothribcage`, and `randombones` crops. The three crops govern the orbit, rib contacts and long shafts. The revised profile uses those crops and preserves local contact and irregular matte rib transitions. The raw PNG is opaque and still has off-black RGB 1 on parts of its perimeter. | Run ten distinct bone subjects using the validated material direction. Check the raw backdrop separately. |
| Seabed sediment | R3 from native `coastoceanfloor01` and an original layout has neutral color but isolated round pebble groups. R4 uses the native full diffuse and local crop `(717, 423, 929, 635)`. It improves embedded grains and tonal range but repeats dark pocket chains at 3 × 3. | Preserve R4's local relief and use a new original continuous layout with isolated native crops before repeating the transfer test. |
| Fractured basalt | A native-first node test paired `dlc2basaltside` for the bedrock with `caverocktile02` for fracture variation. Contact and short lit shoulders read together at 100%. The 3 × 3 repeats without a continuous seam. A repeated diagonal remains a check for large surfaces. | Generate distinct formations across the stone transfer inventory and review their current in-game use scale. |
| Turned silver | An original three-quarter chalice shape and two Skyrim silver crops produce continuous outer and inner lips with close contact under the join. The two longest bright accents are stronger than the native ones. | Test distinct silver uses with the same restrained diffuse response, comparing the body and lip at matched scale. |
| Round copper prop | The new kettle held a continuous bowl and lip in a live oblique node run. A Skyrim kettle crop governed contact while a quiet copper crop supplied hue. The center catch stretches farther across the face than the native comparison. | Check another copper form with a shorter local accent. The plate trials remain paused. |

Plate surface tests on isolated shoulders, complete posed figures and an authored fixture were rejected. The owner selected two [three-quarter plate studies](../../../source_assets/equipment/shared/references/plate_finish/README.md). Use the base cuirass and its exact crop to compare wrought iron, blackened steel, bronze, copper, brass, silver and gold. Give each finish its own native Skyrim evidence. If the installed collection has no suitable visual sample, record the gap and the role of any supplemental external reference.

All seven alloy comparison cases returned PNGs from the Blender node. Six variants used only native Skyrim materials as finish inputs. The copper case used a native kettle crop for edge contrast and an external public-domain hammered copper crop for hue after the archive search found no equivalent native diffuse. The brass and blackened-steel references were visual equivalents, with no claim about the native assets' metallurgy. The full-size review found the shared shallow texture pattern reappearing, particularly on the brighter variants. Treat these as color and material comparisons before testing a recipe across ten distinct subjects.

The owner paused plate trials for a direct ImageGen concept review across ten distinct metal props. Each object was drawn from its brief in a single oblique view using material images alone. The owner flagged repeating polygonal patches on the copper kettle and silver chalice, and low-poly segmentation on the pewter tankard. Review the corrected vessels at native resolution for quiet diffuse color and continuous curvature, retaining contact shadow and short metal highlights. This mixed-metal lot remains under review and is separate from the ten examples required per accepted material.

The owner rejected the masonry and rubble comparisons for weak depth, occlusion, edge light and detail. New trials use native `wrstoneblocks01` and `stonewall01` as visual references and original relief, with no external photos. Judge contact shadows, shaped highlights, pigment shifts and fine relief directly in the generated diffuse or concept. Height and normals describe the appearance to emulate. The owner clarified that these generation trials deliver images. Reapply these checks across natural and other materials. The early stone fixture demonstrated mathematical continuity but missed native painted detail. Real photo-first node checks for dressed wall blocks, irregular rubble and flagstone floors all retained more physical structure and still introduced fine repeated marks. Separate Blender trials kept the source scan's fractured detail and continuous edges. Compare that workflow to the native finish before accepting it. [Stone photo sources and verification](../../art/references/stone-photo-benchmarks.md)

Cinderhold is a live transfer check for four original construction stone surfaces. Test flagstone, rubble walls, laid vault courses and cut dressings at the same 2.2 m tile period in Forward+. Baseline comparison exposed repeated bright patches on the vault at room scale even though the tile joined correctly. The revised charcoal tile puts its variation into small local marks. Track the full stone family examples and owner review independently of this scene check. [Cinderhold material recipes](../../../game/scenes/locations/hub/materials/README.md)

### Portable preflight

The handoff archive contains four replayable manifests with their reference roles and restoration metadata. A separate local output directory rebuilt 21 native PNGs from installed BSA members. All 45 input and comparison PNGs match the original byte hashes. Four Blender 4.2.1 dry runs retained case settings and ordered image roles over 26 cases. This verifies preparation on a moved path. Ten bone subjects, five terracotta corrections and the ten subjects in the [terrain screening manifest](../../art/references/material-benchmark-screening-terrain.json) still need live generation. The sediment witness already has a separately recorded live result.

### Raw output checks

Use the original PNG and report its material review independently of the camera and backdrop. The default modeling plate check now reads full-canvas opacity and the exact black perimeter. The terracotta rerun recovered opacity. The residual one-level black variation is visible in the report, and the material comparison can still inform the next iteration. Run `python tools/art/check_concept_frame.py --opaque-black <png>` and inspect the background and pose separately.

## Review checks

| Compare | Look for |
| --- | --- |
| Full size material face | Similar local tonal range, restrained shifts in hue, and material-specific texture scale. Reject obvious reticles, generic mottling that obscures structure, and a studio or icon finish. |
| Edge, seam or overlap | Plausible variation in painted light and dark with real forms. For worn steel, compare a scratch's dark center and intermittent soft light lip, a rubbed edge and seat of a flush fastener. For leather and cloth, compare where folds and seams compress. |
| Full image and gameplay size | The dominant material, modeled volume and important marks still read when reduced. For creatures, also check anatomy and pose. |
| Tile in a 3 × 3 repeat | The opposite edges connect in each direction without a visible join. Inspect standing color gradients and recognizable repeated landmarks under even scale. |

Run the [Blender benchmark harness](../../../tools/art/run_material_style_probe.py) with `--cases docs/art/references/material-benchmark-cases.json`, a new `--output` directory, and `--save-blend`. Use `--dry-run` to inspect source matches without starting generation. Repeat `--case-id` to resume specific missing or rejected subjects in a new directory while preserving the original evidence. Report both the verified source selection and why each sample passed or failed the visual checks. Compare equivalent reference regions at matched scale.
