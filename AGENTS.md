# godot_rpg_game workspace

## Start here

`godot_rpg_game/` is the Git root. Open [game/project.godot](game/project.godot) in **Godot 4.7 for Windows x86-64, standard single precision**. The project main scene is [game/scenes/game/main.tscn](game/scenes/game/main.tscn). Forward+ is the visual baseline. Use the [game setup guide](game/README.md) to start the game.

| Folder | Ownership |
| --- | --- |
| [`game/`](game/) | Active Godot runtime, addons, published art and audio, scenes, gameplay code, tools, and tests. Godot resource paths start here. |
| [`source_assets/`](source_assets/README.md) | Editable Blender scenes and texturing inputs, reference images, and artist handoffs. Creature sources use `creatures/races/<race>/base_race/` and `creatures/races/<race>/variants/<variant>/`. |
| [`texture_style_references/`](texture_style_references/README.md) | Approved shared texture style images for the authoring workflow. |
| [`vfx_references/`](vfx_references/README.md) | Shared particle textures, motion references, and Niagara examples for visual effects. |
| [`docs/`](docs/) | Development guides, asset provenance, verification, and research by domain. |
| [`codex/`](codex/README.md) | Canonical project skills and the godot_rpg_game plugin. |
| [`dependencies/`](dependencies/blender/README.md) | Vendored authoring add-on sources and setup for licensed tools and Tripo Studio. |
| [`game_enemy_roster_reference/`](game_enemy_roster_reference/README.md) | Pre-reset Godot snapshot with a separate user-data directory. Its editable creature files are under [`source_assets/archive/pre_reset/creatures/`](source_assets/archive/pre_reset/creatures/). |

## Start a 3D equipment or item concept

Use the [image reference workflow](docs/art/image-reference-workflow.md) to choose inputs for equipment, props, creatures, environment pieces and flat materials. It uses the [reference selector](tools/art/select_image_references.py) to resolve the actual input PNGs for materials, anatomy or shape. Run it before ImageGen and use the [frame check](tools/art/check_concept_frame.py) on a generated single-item master. Use the separate tiling path for flat terrain textures.

Open the [equipment texture style guide](docs/art/equipment-texture-style.md) before the first ImageGen call, even for a request as short as “make Boneworn gloves.” Pass the closest approved material, native fit when available, and a 3D study of the relevant item family as actual image inputs. Where a native study has an indexed diffuse from the same model, use that matching sample to calibrate the painted finish. Inspect equivalent areas in the native render, diffuse and generated concept at full size and gameplay scale.

For the first pass, default to one item in one straight orthographic view. When the owner requests alternatives, show them in a numbered review grid and select one standalone image as the master. For a glove use one extended hand from the dorsal top. For a helmet use the straight front. Check the actual result for a single silhouette and the approved diffuse finish before presenting it. After the owner approves the master and requests the remaining views, deliver front, true 90° side, and back as three standalone images of the same item. The [Tripo view workflow](docs/art/equipment-production.md#prepare-orthographic-tripo-inputs) applies to 3D concepts. Flat material textures have their own workflow.

## AI Pipeline image rules

- For an Equipment, 3D Prop, Creature or Environment Asset concept, show a single complete subject in one orthographic view on a solid opaque black background (#000000). Keep the background flat and uniform, with margins around the subject. An explicit background or framing request takes precedence.
- For Tileable Texture, fill the square image with a seamless, top-down diffuse. The material covers the full frame. Custom follows the prompt and the explicitly connected images.
- For a natural tile such as stone or terrain, start with the matching native Skyrim diffuse and use its physical feature scale and surface response as reference. Build an original pattern. In every generated diffuse or concept, paint the local effects that a real material's height, surface normals and light produce. Use tight shadows in recesses, selective highlights on raised turns, plausible color changes and physical fine details. Keep overall tile illumination even. Return the requested image. Actual maps and Blender production work require a separate request.
- Count defaults to 1. In chat, interpret a request such as «grid count 4» as four independent variations under the same brief, project style, reference roles and view. Generate one complete subject per image for an orthographic concept, and keep each candidate as an individually numbered PNG. Assemble a numbered review grid from those outputs in code. The selected candidate is the standalone image for the next edit or one Tripo view.
- Use the relevant project art guidance and matching visual references. Give each role separately. An equipment fit image governs placement. A textured 3D study shows how the material reads on the part. Its matching diffuse sets painted values and the requested surface finish. Follow the [material study before PBR](docs/art/image-reference-workflow.md#study-the-material-before-pbr) for every material. Make contact shadows, local light accents and subtle color variation legible in the color image. Infer steel from plate or piastra when the brief supplies no explicit metal. Let wear follow the requested or approved condition.
- Start the finish study with suitable Skyrim references from the local library or installed archives. Use an outside source for a documented property missing from that collection or when the brief explicitly calls for it. Keep the primary reference and the role of any supplemental input in the test report.
- Include this short negative prompt in project image requests. Avoid comic or cartoon styling, flat solid-color fills, vector illustration, hyperrealism, polished studio or product renders, icon-like bevels and gloss, and synthetic fine grain. A top-down diffuse still uses even illumination. Preserve its material variations and small contact shadows.
- For new equipment described as plate, default to lightly worn metal with edge wear, weathered scratches, tonal variation and small painted highlights. An explicit surface condition takes precedence. [Plate finish](docs/art/equipment-texture-style.md#default-finish-for-plate-equipment)

**Generate** reads the visual defaults below, the [material generation brief](docs/art/material-generation-brief.md) and the reference indexes from the configured Project Folder each time. The texture skill and art guides explain the detailed workflow. When a change also affects the generation request, update the brief or the defaults that Blender reads. See [AI Pipeline Workflow](dependencies/blender/ai_pipeline_workflow/README.md#use-the-project-context).

When validating a new material recipe for reuse, review one matched sample before generating at least ten different examples for the owner's review. The [material transfer checks](docs/art/image-reference-workflow.md#validate-materials-on-different-subjects) apply to equipment, props, creatures, environment pieces and flat materials.

## ImageGen visual defaults

For an isolated three-dimensional subject, use a solid #000000 canvas with opaque pixels, clear margins, and the specified extent of the subject. Follow the workflow's selected camera and use a straight orthographic view for a modeling master by default. For tileable textures, fill the square image with a straight-down seam-free diffuse. Honor explicit framing, palette and finish. Avoid comic, vector, flat solid-color fills, hyperrealism, studio polish, artificial reticles and repeated micrograin.

## Creature modeling pose

For modeling references, pose humanoid characters and humanoid creatures in an orthographic A-pose. Level the head, shoulders and pelvis, hold the arms diagonally down with wrists in line with the forearms, and keep both feet on the same ground plane. For nonhumanoids, show the species' anatomically neutral rest stance with supported feet and readable joints. Keep the same pose, scale and anatomical landmarks across front, side, back and top views. Let an anatomy reference guide dimensions and construction.

## Define the work and record durable decisions

- Before implementing or delegating a change, identify the outcome, owner, write scope, and observable acceptance check. Use a short [task brief](docs/plans/README.md#write-a-task-brief) for routine work.
- Use a [versioned execution plan](docs/plans/README.md#keep-a-versioned-plan-when-work-spans-milestones) for migrations, risky changes across owners, or work that spans sessions. Update its milestones and evidence as the work progresses.
- Record durable architecture choices in the [decision register](docs/decisions/README.md) and link them from their owner guides. Link an earlier decision to its replacement when the contract changes.

## Publish releases for code commits

For each code commit published on `main`, wait for the [release workflow](docs/project/releases.md) to publish its Git tag and hydrated project ZIP. Verify the commit and attached asset as part of handoff. Keep the first two version components and increment the rightmost component unless the project owner calls for a version change.

## Required documentation maintenance

**Every project change must update its affected documentation in the same change set. Do this automatically, without waiting for a request. Apply this across the workspace, including delegated work.**

1. Before editing, identify the owning guide and search for the affected behavior, settings, identifiers, and paths across `docs/`, `codex/`, the root instructions, and any relevant local guides or README files.
2. Record new concepts, obligations, and authoring steps as they are introduced. Revise workflows, examples, diagrams, asset locations, and verification instructions that depend on the change. Remove obsolete instructions and repair links and indexes after moves or deletions. Follow the affected references until every downstream guide and skill teaches the current workflow.
3. Keep the durable facts and accepted exceptions in the owning guide. Update the skill when its decision path or verification procedure changes. For example, new animation conventions update the relevant art or combat guide and the animation workflow, and a Workbench schema or UI change updates the affected authoring guide and Workbench workflow.
4. Review the delivered behavior and documentation together before handoff. Report the documents updated and checks actually run. Record relevant known gaps in the owning guide. For a narrow internal change, capture the smallest durable invariant and leave unrelated material alone.
5. Add one row per affected document or skill to the [documentation changelog](docs/CHANGELOG.md) in the same change set. Insert the newest entries first. Use the actual local timestamp and numeric UTC offset, a repo-relative file link, the change type, and one concrete sentence about what changed. For a move, give both paths. For a deletion, show the former path as code. Preserve earlier rows and skip a separate row for the log table itself.

## On a new clone

Open the Git root in Codex and trust the checkout after reviewing it. The project skills have discovery entries in `.agents/skills/`. A supported Codex client reads the repository marketplace and enables the bundled plugin from the trusted project configuration. Use the [Codex setup](codex/README.md) to verify discovery and the [laptop setup](docs/project/portable-setup.md) for Git LFS and Godot.

For authoring on a new Windows machine, look for the owner's private Blender 4.2 profile archive and apply it through the [Blender and Tripo setup](dependencies/blender/README.md#restore-the-owners-blender-42-profile-after-cloning). Verify the restored theme, keymap, MACHIN3tools, Zen UV, and the other requested tools from their normal entry points. Install any missing Blender MCP and UVPackmaster addon from the checkout. Use the user's licensed installers when required, and ask the user to complete Tripo's OAuth when needed. Install the [RPG Painter Bridge companion](dependencies/substance_painter/README.md#install-on-windows) when the authoring workflow uses Substance 3D Painter.

## Choose the guide for the task

| Work | Read |
| --- | --- |
| Game layout, project conventions, and editor entry points | [Game guide](docs/project/game-guide.md), [engineering and verification](docs/project/engineering-and-verification.md) |
| Launch, import, port to another computer, or run checks | [Laptop setup and Git LFS](docs/project/portable-setup.md), [test fixtures](docs/project/test-fixtures.md) |
| Runtime services, reusable components, and published assets | [Runtime scripts](docs/project/runtime-scripts.md), [shared assets](docs/project/shared-assets.md) |
| Creature rigs, UVs and texturing, and model publishing | [Rig library](source_assets/rig_library/README.md), [humanoid rigging](docs/art/humanoid-rigging.md), [UV and texture authoring](docs/art/uv-and-texture-authoring.md), [world and assets](docs/art/world-and-assets.md), [model catalogue](docs/art/model-catalogue.md) |
| Creature or environment concepts, shape references, or tileable surfaces | [Image reference workflow](docs/art/image-reference-workflow.md), [Skyrim reference library](docs/art/skyrim-reference-library.md) |
| Turn a downloaded Tripo mesh into fitted equipment or prepare Tripo orthographic inputs | [Equipment production](docs/art/equipment-production.md), [equipment texture style](docs/art/equipment-texture-style.md) |
| Register a creature, tune its AI, or rebuild the native addon | [Enemy authoring](docs/ai/enemy-authoring.md), [godot_rpg_game enemy AI](docs/ai/rpg-enemy-ai.md), [native addon guide](docs/ai/native-addon-guide.md) |
| Player controls, combat, weapons, and animation | [Combat and player](docs/combat/combat-and-player.md), [player scenes](docs/combat/player-scenes.md), [shared combat](docs/combat/shared-combat.md), [weapon motion](docs/combat/weapon-motion-reference.md) |
| Workbench, abilities, effects, and loot | [Workbench and data](docs/workbench/workbench-and-data.md), [Workbench addon](docs/workbench/addon-guide.md), [resource schemas](docs/workbench/resource-schemas.md) |
| HUD, inventory, and UI scene authoring | [UI and inventory](docs/ui/ui-and-inventory.md), [UI scene authoring](docs/ui/scene-authoring.md) |
| Campaign progress, preferences, and save data | [Campaign and saves](docs/campaign/campaign-and-saves.md) |
| Hub, Training Ground, and expeditions | [Location scenes](docs/world/location-scenes.md), [Natural Expeditions materials](docs/world/natural-expeditions-materials.md) |
| Reference-game findings or outstanding audit items | [Research](docs/research/), [project audit](docs/project/project-audit.md) |

## Use the matching skill

| Request | Skill |
| --- | --- |
| UV seams, unwrap, atlas packing, or UV quality and automation | [`$godot-rpg-game-uv`](codex/plugins/godot-rpg-game/skills/godot-rpg-game-uv/SKILL.md) |
| Textures, reprojection, bakes, material maps, or the material look of asset concepts and multi-view references | [`$godot-rpg-game-textures`](codex/plugins/godot-rpg-game/skills/godot-rpg-game-textures/SKILL.md) |
| Creature or humanoid rigs, weight painting, IK/FK, or deform export | [`$godot-rpg-game-rigging`](codex/plugins/godot-rpg-game/skills/godot-rpg-game-rigging/SKILL.md) |
| Blender Actions, poses, locomotion, casts, reactions, or animation publishing | [`$godot-rpg-game-blender-animation`](codex/plugins/godot-rpg-game/skills/godot-rpg-game-blender-animation/SKILL.md) |
| In-world VFX, GPU particles, beams, smoke, and impact presentation | [`$godot-rpg-game-vfx`](codex/plugins/godot-rpg-game/skills/godot-rpg-game-vfx/SKILL.md) |
| Workbench, abilities, effects, cards, and gameplay data authoring or balancing | [`$godot-rpg-game-workbench`](codex/plugins/godot-rpg-game/skills/godot-rpg-game-workbench/SKILL.md) |

For independently delegated work, select a [project subagent](codex/agents/README.md) with the relevant ownership and verification responsibilities. Use the generalist for integration across domains.

## Working contracts

- Keep Godot runtime resources inside the active project. Publish creatures and equipment as GLB and keep textures and `.uid` and `.import` sidecars beside their published resources. Cinderhold has a [direct Blender architecture source](docs/world/location-scenes.md#cinderhold-architecture). Keep its Blender scene import enabled. Work on editable art in the actual visible source scene via Blender MCP when connected. Protect unsaved edits before switching files.
- Open Blender 4.2 with the user's normal profile, including their theme, keymap, and enabled add-ons. Reuse their session through Blender MCP when it is on the intended source. Keep preferences intact and put test outputs in temporary folders. See [save and editor checks](docs/project/engineering-and-verification.md#save-and-editor-checks).
- A local path to a downloaded Tripo equipment mesh starts the [equipment production workflow](docs/art/equipment-production.md). Own the fitted source, UVs and material, mount or skin, and verified Godot handoff within the requested scope. Follow the [equipment and item concept workflow](#start-a-3d-equipment-or-item-concept) for art that precedes the mesh handoff.
- Apply the [project texture skill](codex/plugins/godot-rpg-game/skills/godot-rpg-game-textures/SKILL.md) before generating or revising any project texture or material appearance, including ImageGen concepts and multi-view references for 3D assets. Apply it even when the request names only the asset. For gloves, armor, weapons, and other equipment, read the [equipment texture style guide](docs/art/equipment-texture-style.md) and pass its relevant material images and native fit references as actual ImageGen inputs. Specify what each image governs.
- Inspect ImageGen results against their fit and material references before handoff. Use subagent approval only when the owner asks for it. Keep prompts short and save every owner-approved checkpoint with its exact ImageGen input order, prompt, settings, hashes, and original image bytes. Follow the [ImageGen review and archive workflow](docs/art/uv-and-texture-authoring.md#review-and-archive-imagegen-candidates).
- Put tunable gameplay data in the owning Resource and use its Workbench route. Preserve authored IDs, persistent saves, scene interfaces, and existing addon contracts.
- Never add arbitrary hard bounds to editable properties in the UI, data pipeline, or runtime without the project owner's explicit request. Use sensible defaults and soft slider ranges for recommendations. Enforce underlying API, file-format, and mathematical domain requirements and document why a hard bound is needed.
- Use repository-relative documentation links. Keep external research and scratch output optional and machine-local.
- Run the affected game path or fixture after a change. Check Godot output as well as the exit code. Visible automation keeps the desktop pointer free. For an automated direct launch use `-- --test-no-mouse-capture`. Follow the [verification guide](docs/project/engineering-and-verification.md).
- Use Git LFS for formats in [`.gitattributes`](.gitattributes). Keep Godot caches, local checkpoints, and editor recovery files out of staged changes. Preserve required addon binaries and notices with the project.
