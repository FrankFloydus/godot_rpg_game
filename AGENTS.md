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

For authoring on a new Windows machine, look for the owner's private Blender 4.2 profile archive and apply it through the [Blender and Tripo setup](dependencies/blender/README.md#restore-the-owners-blender-42-profile-after-cloning). Verify the restored theme, keymap, MACHIN3tools, Zen UV, and the other requested tools from their normal entry points. Install any missing Blender MCP and UVPackmaster addon from the checkout. Use the user's licensed installers when required, and ask the user to complete Tripo's OAuth when needed.

## Choose the guide for the task

| Work | Read |
| --- | --- |
| Game layout, project conventions, and editor entry points | [Game guide](docs/project/game-guide.md), [engineering and verification](docs/project/engineering-and-verification.md) |
| Launch, import, port to another computer, or run checks | [Laptop setup and Git LFS](docs/project/portable-setup.md), [test fixtures](docs/project/test-fixtures.md) |
| Runtime services, reusable components, and published assets | [Runtime scripts](docs/project/runtime-scripts.md), [shared assets](docs/project/shared-assets.md) |
| Creature rigs, UVs and texturing, and model publishing | [Rig library](source_assets/rig_library/README.md), [humanoid rigging](docs/art/humanoid-rigging.md), [UV and texture authoring](docs/art/uv-and-texture-authoring.md), [world and assets](docs/art/world-and-assets.md), [model catalogue](docs/art/model-catalogue.md) |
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
| Textures, reprojection, bakes, or material maps | [`$godot-rpg-game-textures`](codex/plugins/godot-rpg-game/skills/godot-rpg-game-textures/SKILL.md) |
| Creature or humanoid rigs, weight painting, IK/FK, or deform export | [`$godot-rpg-game-rigging`](codex/plugins/godot-rpg-game/skills/godot-rpg-game-rigging/SKILL.md) |
| Blender Actions, poses, locomotion, casts, reactions, or animation publishing | [`$godot-rpg-game-blender-animation`](codex/plugins/godot-rpg-game/skills/godot-rpg-game-blender-animation/SKILL.md) |
| In-world VFX, GPU particles, beams, smoke, and impact presentation | [`$godot-rpg-game-vfx`](codex/plugins/godot-rpg-game/skills/godot-rpg-game-vfx/SKILL.md) |
| Workbench, abilities, effects, cards, and gameplay data authoring or balancing | [`$godot-rpg-game-workbench`](codex/plugins/godot-rpg-game/skills/godot-rpg-game-workbench/SKILL.md) |

For independently delegated work, select a [project subagent](codex/agents/README.md) with the relevant ownership and verification responsibilities. Use the generalist for integration across domains.

## Working contracts

- Keep Godot runtime resources inside the active project. Publish meshes as GLB, retain textures and `.uid` and `.import` sidecars beside their published resources, and keep direct Blender import disabled. Work on editable art in the actual visible source scene via Blender MCP when connected. Protect unsaved edits before switching files.
- Keep the user's Blender preferences intact during project work. Give separate automated or factory-startup processes temporary preferences and cache directories for their own writes. See [save and editor checks](docs/project/engineering-and-verification.md#save-and-editor-checks).
- For a texture generation request, inspect the [approved style references](texture_style_references/README.md) and use the relevant available images alongside the asset's own references. Follow the [texture guide](docs/art/uv-and-texture-authoring.md).
- Put tunable gameplay data in the owning Resource and use its Workbench route. Preserve authored IDs, persistent saves, scene interfaces, and existing addon contracts.
- Use repository-relative documentation links. Keep external research and scratch output optional and machine-local.
- Run the affected game path or fixture after a change. Check Godot output as well as the exit code. Visible automation keeps the desktop pointer free. For an automated direct launch use `-- --test-no-mouse-capture`. Follow the [verification guide](docs/project/engineering-and-verification.md).
- Use Git LFS for formats in [`.gitattributes`](.gitattributes). Keep Godot caches, local checkpoints, and editor recovery files out of staged changes. Preserve required addon binaries and notices with the project.
