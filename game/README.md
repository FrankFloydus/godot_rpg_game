# godot_rpg_game

godot_rpg_game is a first-person dark fantasy action RPG. Manage your equipment and deck in Cinderhold Refuge, test combat in the Training Ground, or explore the three procedural Natural Expeditions prototypes. In the Godot Project Manager, look for the blue shield and steel sword shown in [the project icon](project_icon.png).

## Run the project

1. Install the standard **Godot 4.7 for Windows x86-64**. This checkout includes the Windows native addons for inventory, enemy AI, and dismemberment.
2. Import [project.godot](project.godot) in the Godot project manager. Let the first asset import finish.
3. Press **F6** with [scenes/game/main.tscn](scenes/game/main.tscn) open, or **F5** to run the project's main scene. Use Forward+ for the intended rendering.

Godot imports the checked-in model exports and the [Cinderhold architecture Blender file](scenes/locations/hub/architecture/refuge_architecture.blend). Install Blender for the first editor import and subsequent architecture updates. Find the other editable Blender files, source meshes, reference views and artist handoffs in the sibling [source_assets directory](../source_assets/). Running the imported game requires Godot and the bundled addon binaries. [Windows setup](../docs/project/portable-setup.md) · [Model catalogue](../docs/art/model-catalogue.md)

## Start playing

Create or load a character from the title screen. Press **I** for inventory, **Q** for the deck or practice card hand, and **Esc** for the pause menu. In the Training Ground, **F1** opens the practice panel with Enemy, Weaponry, and Cards tabs. Aim at the **Life Well** on the left or the **Mana Well** on the right near the entrance and press **E** to refill that resource. [Input owner](scenes/game/main.gd)

The **Training Ground** starts empty. Use **F1 → Enemy** to spawn a Boneworn Magus. It repositions for a clear shot and casts straight and arcing Necrotic Bolts and the channeled Life Drain. Use **Weaponry** to drop practice gear and **Cards** to edit the practice loadout. Press **F1** to resume play and pick up spawned gear with **E**. The pre-reset roster is available in the separate [Enemy Roster Reference project](../game_enemy_roster_reference/project.godot). [Training Ground controls](../docs/ui/ui-and-inventory.md#controls-and-item-lifecycle) · [Compare projectile trajectories](../docs/combat/combat-and-player.md#author-and-check-ballistic-projectiles)

To try **Mouse-directed charged attacks**, enable it in **Esc → Settings**. Hold **RMB** and flick **up** for overhead, **left** to load on the left, or **right** to load on the right. The flick locks the swing direction. Once the arrow lights up, aim normally while holding RMB, then release **RMB** to swing. Use **LMB** for the usual light combo. Guard is disabled while the setting is on. Turn it off to restore guard and movement-directed charges. [Combat controls](../docs/combat/combat-and-player.md#mouse-directed-charged-attacks)

In **F1 → Weaponry**, enable **Show Player Weapon Traces** and use **Contact Preset** to test wall impacts. **Training** stops on valid solid hits at normal reach. **Carry Through** lets a swing continue after a wall impact. **Refuge** uses a shorter, narrower sweep with solid stops. Weapon reach and cleave are editable per family in [Workbench → Weapons → Melee contact](../docs/workbench/workbench-and-data.md#forms-and-inspection).

In Cinderhold, aim at a station and press **E** to use the provisioner, blacksmith, stash, or Training Ground portal. Choose **Training Ground** from the title screen to start practice with **Penitent Flail** and **Sealed Tower Shield** equipped. A character entering through Cinderhold starts practice with a copy of their equipped gear and returns to the hub with their campaign equipment and deck restored.

In your pack, a yellow intersection shows where a held item can replace one other item. Click or drop there to place the held item and take the other one onto the cursor.

## Natural Expeditions prototype

In Cinderhold, go to the blue **Natural Expeditions** portal beside the Training Ground portal and press **E**. Choose **Limestone Caverns**, **Drowned Fen**, or **Splitstone Canyon**. The portal offers a fresh seed on entry. **New Seed** rolls another, and entering a known seed reproduces its terrain. Use **F1** or **Esc** to reopen the selector, **E** at the far portal to finish a route, or **Return to Cinderhold** to resume the same character. These are first-person traversal prototypes.

In Godot, open [Natural Expedition Preview](scenes/locations/natural_dungeon/natural_dungeon_preview.tscn) and press **F6** to use the same generator directly. The root Inspector can select a biome and seed for immediate play when **Open Selector on Start** is off. [Authoring and verification](../docs/art/world-and-assets.md#natural-expeditions-prototype)

## Dungeon layout study

Open [Dungeon Preview](scenes/locations/dungeon_preview/dungeon_preview.tscn), select **DungeonPreview**, and click **Randomize Dungeon** in the Inspector. The route family, branches, loops, and room openings vary with the layout seed. **Minimum Room Side** and **Maximum Room Side** resize the footprints in meters. **Enclosed (See-through)** lets you inspect full rooms from above or from the entrance camera. Switch to **Room Comparison** and click **Reroll Sockets** to compare different wall-backed features and light setups inside the same shell. [Preview controls](../docs/art/world-and-assets.md#dungeon-layout-study)

With **Dungeon Preview** active, press **F6** to spawn at the generated entrance in first person. Use **WASD** and the mouse to explore, **Shift** to sprint, and **Space** to jump. **Esc** releases the cursor and left-click captures it again.

## Contribute or use Codex

Start with the [workspace agent guide](../AGENTS.md) and [portable setup](../docs/project/portable-setup.md). Find screens in [scenes/ui](scenes/ui), the editor Workbench in [addons/rpg_workbench](addons/rpg_workbench), and runnable checks in [tests](tests).

Third-party notices live with their addons. [AI system notices](addons/godot-ai-system/LICENSE.md) · [Dismemberment notices](addons/godot-dismemberment/THIRD_PARTY_NOTICES.md)
