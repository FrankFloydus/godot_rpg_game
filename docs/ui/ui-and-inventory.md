# UI and inventory

This guide covers the game screens, item presentation, inventory transactions, and physical cards. Changes to these systems often cross a scene, an interaction script, and a data owner. Follow the production path before changing any one of them.

## Find the owner

| Work | Start here |
| --- | --- |
| Screen composition, menu transitions, input routing | [Main scene](../../game/scenes/game/main.tscn), [game session](../../game/scenes/game/main.gd), [project settings](../../game/project.godot) |
| Shared game theme and palette | [Theme resource](../../game/shared/ui/theme/rpg_gear_theme.tres), [MenuFrame](../../game/shared/ui/theme/menu_frame.gd) |
| Pack, equipment, stash, merchant, blacksmith | [Inventory scene](../../game/scenes/ui/inventory/inventory_ui.tscn), [screen controller](../../game/scenes/ui/inventory/inventory_ui.gd) |
| Cursor, drag, split, and grid interaction | [Carry controller](../../game/scenes/ui/inventory/inventory_carry.gd), [grid view](../../game/scenes/ui/inventory/inventory_grid.gd), [equipment slot](../../game/scenes/ui/inventory/inventory_equipment_slot.gd) |
| Placement, ownership, eligibility, transactions, and inventory persistence | [Inventory model](../../game/script/inventory/inventory.gd), [cursor journal](../../game/script/inventory/backpack_cursor.gd), [stash endpoints](../../game/script/inventory/stash_inventory.gd), [native equipment adapter](../../game/addons/godot-spatial-inventory/inventory_equipment.gd) |
| Item definitions, names, stats, filtering text, affixes, and prices | [Item API](../../game/script/items/items.gd), [gear records](../../game/shared/catalogs/equipment/gear_records.tres), [affix records](../../game/shared/catalogs/equipment/affix_records.tres), [loot records](../../game/shared/catalogs/equipment/loot_records.tres) |
| Inventory icon lookup and tooltip format | [Item art](../../game/shared/ui/items/item_art.gd), [tooltip controller](../../game/shared/ui/items/item_tooltip.gd), [tooltip pane](../../game/shared/ui/items/item_tooltip_pane.tscn) |
| Inventory colors and Workbench swatches | [Appearance resource](../../game/shared/ui/inventory/inventory_item_style.tres), [property definitions](../../game/data/presentation/inventory_item_style.gd), [shared painter](../../game/shared/ui/inventory/inventory_appearance.gd), [preview](../../game/shared/ui/inventory/inventory_appearance_preview.gd), [Workbench window](../../game/addons/rpg_workbench/workbench_window.gd) |
| Physical cards, collection, loadout, and casting | [Card item model](../../game/script/cards/card_items.gd), [deck model](../../game/script/cards/card_deck.gd), [card catalogue](../../game/script/catalogs/card_catalog.gd), [card interface](../../game/scenes/ui/cards/card_interface.gd), [shared loadout](../../game/shared/ui/cards/card_loadout.gd) |

## Work with the authored scenes

The production game instances its major UI screens under the `Interface` CanvasLayer in [scenes/game/main.tscn](../../game/scenes/game/main.tscn). Open the relevant `.tscn` in Godot to edit layout, spacing, typography, scroll regions, and visible controls. Scripts bind data and signals, present the selected mode, and instance the authored templates for variable-length lists and cards. Keep new fixed controls, fixed layout, empty states, and repeatable visual templates in scenes.

| Scene | Editor and runtime responsibilities |
| --- | --- |
| [Inventory](../../game/scenes/ui/inventory/inventory_ui.tscn) | Defaults to an editor preview of Equipment, Your Pack, and Character. Toggle the hidden Catalogue, Storage, or Smith and SmithPack branches to inspect their layouts. The controller turns the appropriate branches on for `inventory`, `vendor`, `stash`, or `smith`. Equipment wells and grid controls are actual scene nodes. The real model supplies their contents at runtime. |
| [Inventory carry](../../game/scenes/ui/inventory/inventory_carry.tscn) | Owns the authored split dialog under `SplitLayer`. The controller opens it, focuses the quantity input, and handles what the cursor holds. |
| [Item tooltip](../../game/shared/ui/items/item_tooltip.tscn) and [pane](../../game/shared/ui/items/item_tooltip_pane.tscn) | The shell follows the pointer. It instances pane templates for the target item and any equipped counterparts. The pane owns heading, art, detail rows, and optional price. The tooltip never takes mouse focus. |
| [HUD](../../game/scenes/ui/hud/hud.tscn) and [menus](../../game/scenes/ui/hud/hud_menus.tscn) | Distinguish always-visible gameplay content from menu pages. The controller fills vitals, the aimed enemy readout, status badges, notices, pause/settings, lifetime stats, and achievements from the appropriate model or game session. |
| [Title](../../game/scenes/ui/title/title_screen.tscn) | Ten character slots plus the creation form, Training Ground, Settings, and Quit. The title emits selection and creation intent. [CharacterSlots](../../game/script/save/character_slots.gd) validates 1–24-character names, lists the saved roster, and resolves storage by numeric slot. |
| [Training roster](../../game/scenes/ui/training/training_roster.tscn) | F1 opens Enemy, Weaponry, and Cards tabs. The Enemy tab lists the Boneworn Magus. The session owns spawning, training state, and the separate inventory and deck. |
| [Natural Expeditions preview](../../game/scenes/locations/natural_dungeon/natural_dungeon_preview.tscn) | Owns the editable biome selector, seed control, and exploration HUD. **F1** and **Esc** open the selector in an expedition. The prototype owns its own camera and controls until **Return to Cinderhold** restores the main interface. |
| [Card interface](../../game/scenes/ui/cards/card_interface.tscn) and [loadout](../../game/shared/ui/cards/card_loadout.tscn) | The interface owns the in-combat fan, grip art, and mode-specific shade. The loadout scene handles collection browsing and equipped slots, including its Training Ground instance. |
| [Bestiary](../../game/scenes/ui/bestiary/bestiary_ui.tscn) and [Combat Log](../../game/scenes/ui/combat_log/combat_log_ui.tscn) | Bestiary owns portrait/record browsing, discovery presentation, and ability chips. Combat Log owns browsing and filtering existing combat events. Their controllers receive session data. |
| [Destruction confirmation](../../game/scenes/ui/inventory/destroy_item_dialog.tscn) | The session instances it only for an eligible item discarded in the Refuge. A successful confirm is the point at which ownership changes. |

### Enemy target and ally feedback

The **EnemyTarget** HUD group is anchored at the top center. It displays the selected living enemy's red Life, gold stun-buildup track, and rarity-tinted name. An unobstructed aim ray acquires a target within 25 m. Once acquired, an enemy actively targeting the player in combat keeps its readout while in range. Otherwise the HUD retains it for up to two seconds while it remains in the forward half-plane and fades during the final quarter-second. Acquiring another enemy switches immediately. Death, despawn, leaving range, and suspending gameplay clear the HUD. Enemy bleed and stun badges stay attached to their actor. Verify both active combat and ordinary aim loss in Training Ground. Use a pillar to check that cover blocks fresh acquisition. [HUD scene](../../game/scenes/ui/hud/hud.tscn) · [Training Ground fixture](../../game/tests/training_ground.gd) · [Session targeting](../../game/scenes/game/main.gd)

When a summoned companion casts or deals damage, the Combat Log offers an **Allies** source filter. Companion damage numbers use orange. Verify with **Oathbound Three** in Training Ground. [Combat Log](../../game/scenes/ui/combat_log/combat_log_ui.tscn) · [Companion fixture](../../game/tests/allied_skeleton_card.gd)

### Layout, visual states, and focus

- Use the shared theme resources for near-black surfaces, thin iron-grey borders, typography, and normal, hover, focus, pressed, and disabled states. Preserve semantic colors such as item identity state, combat feedback, and placement validity. Change shared theme tokens or variations when a visual treatment belongs to multiple screens.
- Preserve `unique_name_in_owner` for scene nodes referenced as `%Name`. Check other hard-coded node paths before renaming or moving nodes. Keep an editor-readable default view and runtime visibility wiring.
- Compose with Godot containers and anchors. The authored logical viewport is 1280×800, with `canvas_items` stretch and `expand` aspect. Test the actual viewport bounds at short and narrow window sizes. Treat logical UI dimensions and physical image pixels separately when capturing samples.
- Bound the body of long galleries and lists with a scroll container. Include scrollbar width in column calculations and preserve the minimum interactive size of children. Training reflows the current tab and builds its focus chain from that tab's real controls. Retain wheel access to the last cards and rows.
- Put initial focus on a meaningful visible control. Keep hidden mode and tab branches outside focus navigation. Restore focus on returning from character creation or a nested menu. In the inventory, a focused stash search accepts the letter I as text. Escape clears a split, carry, identification cursor, or native drag before it closes the board.
- Keep purely decorative and overlay controls set to `MOUSE_FILTER_IGNORE` where appropriate. Test actual `gui_get_hovered_control()`, focus, and mouse delivery before adjusting click handlers. Use `get_global_transform_with_canvas()` when crossing local, viewport, or scrolled grid coordinates.
- Route gameplay modal changes through [the game session](../../game/scenes/game/main.gd). It manages input capture, gameplay activity, player movement, whether world effects may advance, and return to the prior mode. A modal drawing over gameplay can still consume gameplay input.

## Inventory model and persistence

### Ownership and dimensions

[Inventory](../../game/script/inventory/inventory.gd) owns the per-ID item dictionaries, gold, equipped placements, grid endpoints, and transaction results. Godot's `SpatialInventory` extension holds placement geometry and provides the checked placement and transfer operations. The UI reads `get_item`, `get_grid`, `equipped_id`, and `equipped_anchor`. Use the gameplay model to preview and commit changes so ownership, gold, equipment requirements, sounds, and save signals remain consistent.

| Owner | Baseline geometry or role |
| --- | --- |
| `bag` | 12 columns × 6 rows. The runtime view scrolls migrated saves with additional rows. |
| `vendor` | 10 columns × 7 rows for Cinderhold's provisioner stock. |
| `stash:0` through `stash:4` | Five per-character 12×12 grids. Each has independent placements and may gain recovery rows during migration. |
| `equipment` | Ten named slots, including two rings, two hands, and belt. Equipment anchors the item once and can reserve an extra slot for a two-handed weapon. |
| Displaced backpack item | One temporarily detached item still owned by the inventory. The [cursor journal](../../game/script/inventory/backpack_cursor.gd) remembers each swap's original and expected placements. |

Footprints come from the item definition and remain in authored orientation. A weapon well has its own fixed scene dimensions. It centers the item using its actual cell footprint. The main-hand and off-hand wells keep their frame when a 1×3 weapon, a shield, or a two-handed weapon occupies them. `equipped_anchor` identifies the actual owner when the other hand is reserved. The reserved slot shows the lock and rejects incompatible actions. Empty wells show their empty state and faint slot art.

Standard one-handed weapons can use either hand and rings can use either ring slot. Other slot requirements, unidentified gear restrictions, and displaced-item fit checks belong to the model and native equipment adapter. A click returning an item to the equipment slot that still owns it succeeds without a new equipment transaction. Keep that source-return path distinct from previewing a move into another slot.

### Placement and transaction boundaries

1. The grid and carry views translate an input position into an item ID or a candidate top-left cell. The art under the cursor uses the center of the complete footprint. A footprint overlapping a clipped grid can still target its in-bounds clamped position just outside the visible edge.
2. The same footprint must drive both highlight and commit. Apply the model's preview functions to the candidate cell and show a valid or invalid state. The placement stays in that cell when blocked. Quick transfer and other explicit first-fit actions may search for space.
3. Click carry and native drag both use the checked backpack cursor transaction when moving a pack item within the pack. An accepted single-item swap paints only the overlap cells yellow and places the incoming item while carrying the displaced one. The displaced item can be placed or swapped again. Multiple distinct overlaps reject the entire candidate. Compatible supply stacks follow their normal merge rules. Cancel restores the swap journal or uses the model's safe fallback. The merchant, stash transfer, split, and identification routes use their own checks.
4. Use atomic changes for both placements and item records. A success updates the authoritative state before emitting the relevant notifications. A denial leaves ownership and gold intact. [Inventory sounds](../../game/scenes/ui/inventory/inventory_sounds.gd) sends one grab cue when picking up and one item-specific placement cue on a successful place or quick action. The session owns world pickup/drop audio and keeps trade and lifetime accounting on committed events.
5. Outside-panel drop emits intent to the session. The pack or equipment still owns the item at that point. The session finds a valid world drop point in the Training Ground, or asks for destruction confirmation in the Refuge. Merchant stock, stash stock, a split stack, and an identification cursor are never promoted to world drops by that gesture.

[Inventory save and restore](../../game/script/inventory/inventory.gd) serializes stable item IDs, full records, valid placements, equipment, gold, five stash tabs, and the permanent merchant stock. The save uses a safe layout during a cursor swap and can add recovery rows when needed. Restore stages a fresh model, migrates legacy orientation and dimensions, and replaces the live data only on success. Preserve older records rather than depending on today's default bag height. [Character slots](../../game/script/save/character_slots.gd) route this state to the correct character checkpoint through [SaveStore](../../game/script/save/save_store.gd). Training binds a temporary inventory/deck. The campaign objects are restored on exit.

### Stash, merchant, and blacksmith

- Stash tabs use the same inventory model and grid view. Changing the tab reroutes the endpoint without moving held stock implicitly. Text search requires all terms to match the visible item name, base, type, or visible details. Rarity and type filters highlight or dim without altering the native layout. Unidentified gear never supplies hidden affixes to search, and unidentified cards supply no catalogue rarity, title, art, or description.
- Stackable supplies can merge during a checked movement. A split remains part of its source until the selected quantity commits. Bulk stash transfer can use available partial stacks and retains any remainder.
- The Refuge provisioner uses the merchant surface and the shared buy and sell operations. The character checkpoint carries that merchant stock. Gold is shared with the active character, and stock changes only after the trade's funds and placement checks pass.
- The blacksmith selects an identified gear item in the pack. Recipes and material requirements come from authored item data. Inventory crafting consumes the ingredients and applies the forged item record in one transaction. The UI shows recipe needs and the model's availability result.

## Controls and item lifecycle

| Context | Input |
| --- | --- |
| Gameplay | I opens the pack. E interacts with targeted actors such as the merchant, stash, and blacksmith. Q opens the character deck in Cinderhold and the practice hand in the Training Ground. |
| Mouse-directed charged attacks | Enable in **Esc → Settings**. Hold RMB and flick up, left, or right once to lock the wind-up. Aim normally once the arrow lights up, then release RMB to swing. Use LMB for light attacks with supported melee weapons. Guard is disabled in this mode. |
| Pause on focus loss | Open **Settings → General** from the title or pause menu. This defaults to off, so gameplay keeps running when you switch to another window. Turn it on to pause automatically. **Esc** opens the pause menu in either mode. |
| General inventory use | Left-click an item to carry it, then left-click a destination to place it. Native left drag is also supported. Right-click ordinary gear in the pack to quick-equip, or right-click worn gear to return it to the bag when it fits. |
| Item tooltip | Hover for details, hold Shift for equipped comparisons, and hold Alt for advanced affix information. Comparisons show signed changes on shared stats. Hidden records are filtered before either tooltip variant. |
| Stash | Ctrl+left-click transfers the selected item or stack between pack and the current tab. Ctrl+right-click transfers matching stackable supplies up to capacity. Click carry and native drag support exact placement. |
| Merchant | Ctrl+left-click a catalogue item to buy or a pack item to sell. Carry between the grids to trade through the checked placement path. The merchant tooltip shows the purchase price. |
| Stack splitting | Shift+left-click a stack with at least two units in the pack or stash. Set an amount from 1 to one less than the stack and confirm with Enter or Split. Place the carried amount in the pack or stash. Escape or right-click cancels the carry or the quantity dialog. |
| Identification | Right-click a Scribe's Seal in the pack, then left-click eligible unidentified gear or a physical card in the pack. Escape or right-click cancels. Invalid targets leave the Seal and target untouched. |
| Learning a card | Right-click the identified physical card in the pack to add it to the bound collection. Duplicate cards stay in the pack. |
| Training Ground | The arena starts empty. F1 opens the practice panel. **Enemy** can spawn the Boneworn Magus and show ability traces for its straight and arcing bolts. **Weaponry** drops gear on the ground for pickup and shows optional weapon traces. Choose a **Contact Preset** to compare how the weapon strikes walls and physical practice targets. **Cards** edits a practice loadout. Close the panel and press Q to play from it. Reset the arena to clear actors and refresh spent training cards. |
| Menu navigation | Escape cancels the current sub-action or navigates back. Inventory handles I and Escape while open. The title handles Escape in character creation. |

The panel stays on the current tab when you drop gear. **Weaponry** drops one item per selection on the next physics tick, including repeated selections received before the same tick. Press **F1** or click **Close** to resume play. The [Enemy Roster Reference project](../../game_enemy_roster_reference/project.godot) retains the pre-reset spawn and Horde rush workflows for reference.

Equip a two-handed mace and tap **left mouse button** for the left, right, down-left, and down-right light swings in order. Tap again within the combo window to repeat from the left swing. In the default controls, hold **A** as you start a charge to sweep left, **D** to sweep right, or **W** for an overhead smash. You can let go of the movement key once the wind-up starts. Keep holding attack through automatic release at about 1.5 seconds at normal attack speed, or release after about half a second to start the heavy sooner.

The [HUD scene](../../game/scenes/ui/hud/hud.tscn) authors the mouse-directed selector around the aim dot. The caption prompts for a single flick and the first selected direction stays highlighted through the hold. The selector hides gestures the equipped weapon lacks, takes no pointer focus, and closes on RMB release or when a menu opens. The [settings page](../../game/scenes/ui/hud/hud_menus.tscn) exposes the saved combat mode for both title and pause.

Equip a single one-handed sword and tap **left mouse button** for left, right, left diagonal, and right diagonal. Hold through release for the left, right, and down heavies. Chain the next attack before the combo window expires to keep advancing. [One-handed sword attack slots](../combat/combat-and-player.md#greatsword-one-handed-mace-axe-and-sword)

Entering **Training Ground** from the title equips **Penitent Flail** and **Sealed Tower Shield**. Entering from Cinderhold copies the character's equipped gear into the practice inventory. Select **Penitent Flail** in **Weaponry** to spawn another. Tap **left mouse button** for left diagonal, right diagonal, down, and down-right. Hold until the wind-up settles, then release to use the current heavy. The first heavy is a level left swing, and the second is a rising left swing. The normal pack footprint is 2×3, and the flail fits either hand. [Flail controls and chain simulation](../combat/combat-and-player.md#one-handed-flail)

Spawn and pick up two **Crypt Knives** from **Weaponry**, then use the pack to equip one in each weapon hand. Tap LMB for the four-cut dagger chain. Hold for the two-dagger downward strike, then hold again during the combo to load the paired thrust. [Paired dagger controls](../combat/combat-and-player.md#paired-daggers)

In **F1 → Weaponry → Contact Preset**, **Training** uses standard reach and lets solid contacts stop the weapon. **Carry Through** uses standard reach with solid-surface effects and follow-through. **Refuge** shortens and narrows the sweep and allows solid stops. A new practice visit starts in Training. Changes apply only in the arena. Verify selection and trace rendering in [the Training Ground fixture](../../game/tests/training_ground.gd).

The two-handed mace uses its close ready pose with normal weapon sway in the Training Ground. Check the ready pose on pickup, then watch the mace settle back into it after a swing.

### Identification and cards

[PackSupplies](../../game/script/inventory/pack_supplies.gd) defines ordinary 1×1 materials, Scribe's Seals, and the physical card format delegated to CardItems. Only crafting materials and Seals stack, with a maximum of 50. Cards use individual placements.

Rare gear can store full affix rolls while remaining marked `unidentified`. Render `Items.visible_name` and the concealed tooltip branch. Keep private rolled data out of the UI until identification. The model denies equip and forge while unidentified. `Inventory.identify_item` consumes exactly one Seal and reveals the target at its existing location with its existing ID and gear roll. If the Seal's last unit is used its cell is freed.

A physical card from an older save uses a 1×1 placement. Before identification, the card has generic art and hides the catalogue effect. Identification reconstructs display fields from [the catalogue](../../game/script/catalogs/card_catalog.gd). The model can store or sell a physical card under the normal rules. Learning uses the bound [CardDeck](../../game/script/cards/card_deck.gd), adds the unlock, consumes the physical item, and rolls the unlock back if consumption fails.

A campaign loadout has three slots and accepts owned cards. Edit it in the Refuge. In the Training Ground, Q presents the fan under a dim shade, releases the mouse, and temporarily slows the world. Selecting a card queues the real cast for physics. The session restores input and time scale on close and marks a cast as used when its gameplay use resolves. Training opens all registered cards in a separate practice deck while preserving the campaign's collection, loadout, and tracked buffs.

## Appearance authoring and renderer parity

Open **Workbench → Presentation → Inventory appearance**. The authored [appearance resource](../../game/shared/ui/inventory/inventory_item_style.tres) is the single game source. The page's draft appears in the [Workbench preview](../../game/shared/ui/inventory/inventory_appearance_preview.gd) as identified, unidentified, hovered, valid drop, invalid drop, swap overlap, and compatible equipment samples. Use **Save** to persist the draft and **Reload** to reread the source on disk.

| Properties | Visible use |
| --- | --- |
| Identified / unidentified fill | Resting placed-item tint, selected by identification state and shared across pack, stash, merchant, and filled equipment. RGBA. |
| Identified / unidentified hover fill | Alternative fill for a highlighted item when Highlight Items is enabled. RGBA independent of the matching resting color. |
| Highlight Items | Switches selection and hover behavior between their highlight fills and resting fills. |
| Outline Color | Thin item outline. Alpha zero leaves the outline invisible. |
| Grain Opacity | Optional texture drawn over the placed fill. Zero skips the texture. |
| Valid / Invalid Drop Color | Color of the footprint feedback for approved or denied placement. Compatible equipment uses the valid color. |
| Drop Fill Opacity | Interior opacity of placement previews, including the yellow swap intersection. The outline stays visible at zero. |
| Equipment Highlight Opacity | Opacity of the compatible equipment-slot treatment. Zero hides that treatment. |

The current placed-fill contract is **display RGB interpolated from `MenuFrame.WELL` to the authored color by its alpha, then drawn opaque**. This intentionally gives the game and the editor preview the same perceived fill. Alpha zero matches the empty well, alpha one displays the authored RGB, and the grain and outline are separate layers. Keep project HDR 2D enabled for unrelated rendering. Grid placement overlays and equipment fit have their own drawing paths. Test those layers separately when changing opacity.

The resource setters emit `changed` and the existing views queue a redraw. Workbench edits a draft so that an unsaved change only affects the draft preview. Workbench refreshes cached resources after Save. A running editor game also checks the authored file on opening an inventory surface and at 0.75-second intervals while it remains visible. A bundled game reads the packaged asset at launch. When diagnosing a report, verify the production asset and values, determine whether the edited controls are the resting or hover state, check the fill away from the item icon and outline, and compare the editor preview with a fresh native game render. Keep the user's resource intact by using an isolated project copy for disk-mutation tests.

## Verification

Run these commands from the project root with the Godot 4.7 editor executable. Replace `godot` with the project's configured binary if it has a different command name. Import a fresh checkout before running scenes or scripts. The inventory model needs the bundled native `SpatialInventory` extension.

```powershell
godot --headless --path . --import
godot --headless --path . --script res://tests/inventory_revision.gd
godot --headless --path . --script res://tests/inventory_supplies.gd
godot --headless --path . --script res://tests/stash_inventory.gd
godot --headless --path . --script res://tests/deck_cards.gd
godot --headless --path . --script res://tests/training_ground.gd
godot --headless --path . --script res://tests/ui_presentation.gd
godot --headless --path . --script res://tests/map_reveal.gd
godot --path . --rendering-method forward_plus --resolution 1280x800 --script res://tests/inventory_appearance_render.gd
```

Choose the affected checks. [Inventory revision](../../game/tests/inventory_revision.gd) covers click carry, native drag, swaps and cancellation, equipped ownership, identification, physical cards, UI feedback, and item cues. [Supplies](../../game/tests/inventory_supplies.gd) and [stash](../../game/tests/stash_inventory.gd) cover their model and session seams. [Card tests](../../game/tests/deck_cards.gd) and [training tests](../../game/tests/training_ground.gd) cover campaign/training separation. The Training Ground fixture also checks right-click, picker focus and cancellation, repeated item requests, and an alerted horde that advances after the roster closes. [UI presentation](../../game/tests/ui_presentation.gd) checks card shades and content-sized achievement toasts. [Appearance render](../../game/tests/inventory_appearance_render.gd) needs a native display and samples pixels. Its headless branch deliberately skips rendering.

For visual or input changes, open the affected scene in the editor and run the normal game entry point at normal and compact window sizes. Exercise keyboard focus, Escape recovery, scroll to the last entry, and real pointer hover/drag. In a native HDR pixel check, convert the viewport's linear readback to display RGB before comparing it with an authored color or screen capture. Keep art, borders, and hover out of a resting-fill sample. If a second Godot editor reports locked Windows extension DLLs, use an isolated project copy for mutation tests. Leave a user's open editor and character checkpoints alone.

Update this guide when adding, changing, or removing a UI system, owner, input behavior, authored path, inventory format, or verification command. Update the closest [UI agent guide](scene-authoring.md) when its routing or obligations change.
