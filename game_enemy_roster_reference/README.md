# godot_rpg_game

godot_rpg_game is a first-person dark fantasy action RPG. Manage your equipment and deck in Cinderhold Refuge, test combat in the Training Ground, or explore the three procedural Natural Expeditions prototypes.

## Run the project

1. Install the standard **Godot 4.7 for Windows x86-64**. This checkout includes the Windows native addons for inventory, enemy AI, and dismemberment.
2. Import [project.godot](project.godot) in the Godot project manager. Let the first asset import finish.
3. Press **F6** with [scenes/game/main.tscn](scenes/game/main.tscn) open, or **F5** to run the project's main scene. Use Forward+ for the intended rendering.

Editable Blender files live with the enemy, item, or location they serve. Multi-owner source files are indexed alongside their runtime assets in the [model catalogue](MODEL_CATALOGUE.md). Running the game requires Godot and the bundled addon binaries.

## Start playing

Create or load a character from the title screen. Press **I** for inventory, **Q** for the deck or practice card hand, and **Esc** for the pause menu. In the Training Ground, **F1** opens enemy, weapon, and card options. Aim at the **Life Well** on the left or the **Mana Well** on the right near the entrance and press **E** to refill that resource. [Input owner](scenes/game/main.gd)

Left-click an enemy card to spawn one at a random position on the arena floor. Right-click a card to choose up to 30, and enable **Horde rush** to spawn the group farther away and have it engage you. Enemy and item spawns leave the roster open. Press **F1** to resume play and pick up spawned gear with **E**. [Training Ground controls](docs/agents/ui-and-inventory.md#controls-and-item-lifecycle)

The Training Ground enemy roster includes **Saltjaw Croaker**, **Shroudback**, **Rattlewing**, **Saltblind Lamprey**, **Marrow Stilt**, and **Tallow Gastropod**. Their Bestiary entries show both abilities and their effects. [Creature combat guide](docs/agents/combat-and-player.md#undervault-creatures)

To try **Mouse-directed charged attacks**, enable it in **Esc → Settings**. Hold **RMB** and flick **up** for overhead, **left** to load on the left, or **right** to load on the right. The flick locks the swing direction. Once the arrow lights up, aim normally while holding RMB, then release **RMB** to swing. Use **LMB** for the usual light combo. Guard is disabled while the setting is on. Turn it off to restore guard and movement-directed charges. [Combat controls](docs/agents/combat-and-player.md#mouse-directed-charged-attacks)

In **F1 → Weaponry**, enable **Show Player Weapon Traces** and use **Contact Preset** to test wall impacts. **Training** stops on valid solid hits at normal reach. **Carry Through** lets a swing continue after a wall impact. **Refuge** uses a shorter, narrower sweep with solid stops. Weapon reach and cleave are editable per family in [Workbench → Weapons → Melee contact](docs/agents/workbench-and-data.md#forms-and-inspection).

In Cinderhold, aim at a station and press **E** to use the provisioner, blacksmith, stash, or Training Ground portal. Choose **Training Ground** from the title screen to start practice with **Penitent Flail** and **Sealed Tower Shield** equipped. A character entering through Cinderhold starts practice with a copy of their equipped gear and returns to the hub with their campaign equipment and deck restored.

In your pack, a yellow intersection shows where a held item can replace one other item. Click or drop there to place the held item and take the other one onto the cursor.

## Natural Expeditions prototype

In Cinderhold, go to the blue **Natural Expeditions** portal beside the Training Ground portal and press **E**. Choose **Limestone Caverns**, **Drowned Fen**, or **Splitstone Canyon**. The portal offers a fresh seed on entry. **New Seed** rolls another, and entering a known seed reproduces its terrain. Use **F1** or **Esc** to reopen the selector, **E** at the far portal to finish a route, or **Return to Cinderhold** to resume the same character. These are first-person traversal prototypes.

In Godot, open [Natural Expedition Preview](scenes/locations/natural_dungeon/natural_dungeon_preview.tscn) and press **F6** to use the same generator directly. The root Inspector can select a biome and seed for immediate play when **Open Selector on Start** is off. [Authoring and verification](docs/agents/world-and-assets.md#natural-expeditions-prototype)

## Dungeon layout study

Open [Dungeon Preview](scenes/locations/dungeon_preview/dungeon_preview.tscn), select **DungeonPreview**, and click **Randomize Dungeon** in the Inspector. The route family, branches, loops, and room openings vary with the layout seed. **Minimum Room Side** and **Maximum Room Side** resize the footprints in meters. **Enclosed (See-through)** lets you inspect full rooms from above or from the entrance camera. Switch to **Room Comparison** and click **Reroll Sockets** to compare different wall-backed features and light setups inside the same shell. [Preview controls](docs/agents/world-and-assets.md#dungeon-layout-study)

With **Dungeon Preview** active, press **F6** to spawn at the generated entrance in first person. Use **WASD** and the mouse to explore, **Shift** to sprint, and **Space** to jump. **Esc** releases the cursor and left-click captures it again.

## Contribute or use Codex

Start with the [project layout and agent guide](AGENTS.md#project-layout). Find screens in [scenes/ui](scenes/ui), the editor Workbench in [addons/rpg_workbench](addons/rpg_workbench), and runnable checks in [tests](tests).

Third-party notices live with their addons. [AI system notices](addons/godot-ai-system/LICENSE.md) · [Dismemberment notices](addons/godot-dismemberment/THIRD_PARTY_NOTICES.md)
