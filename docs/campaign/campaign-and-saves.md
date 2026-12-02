# Character sessions and saves

Use this guide when changing session entry, character slots, save data, Training Ground isolation, inventory, card persistence, or merchant state. [scenes/game/main.gd](../../game/scenes/game/main.gd) wires those paths together from [scenes/game/main.tscn](../../game/scenes/game/main.tscn). The systems below own their records and validation. See [World and assets](../art/world-and-assets.md) for geometry and authored placement, [Workbench and data](../workbench/workbench-and-data.md) for tuning, and [UI and inventory](../ui/ui-and-inventory.md) for interaction and presentation.

## Session and character entry

| Entry | Owner and result |
| --- | --- |
| Title screen | `_show_title()` obtains slot summaries through [CharacterSlots](../../game/script/save/character_slots.gd). `_select_character(slot)` loads the selected slot. |
| Create a character | `_create_character(slot, name)` requires the title session and a free slot. Names are trimmed, must contain 1–24 characters, and reject ASCII control characters. The slot number is the identity. A fresh campaign receives 30 gold, a starter weapon, and a stocked hub vendor. |
| Resume a character | `_select_character()` loads the checkpoint and stages its inventory before entering the campaign. If inventory validation fails, the title displays the error and keeps the selected checkpoint intact. `_begin_campaign()` restores the deck, progression, lifetime statistics, and bestiary after a successful inventory restore. Equipment and progression are applied before saved Life, Mana, Ward, and Stamina are clamped to the current caps. Login starts at the hub. |
| Enter Training | Title entry creates a `PRACTICE` session equipped with Penitent Flail and Sealed Tower Shield. A character entering from the hub starts with a practice copy of their equipped campaign gear and uses a separate inventory, progression object, and card deck. Both entries start with an empty arena. Use **F1 → Enemy** to spawn actors. Leaving restores the campaign bindings, vitals, and card effects. Training opens the Bestiary view and supports test weapon drops and card use. Practice progress stays in the temporary session. |

The **Natural Expeditions** portal launches a disposable [traversal preview](../art/world-and-assets.md#natural-expeditions-prototype) inside Main. The game parks the current hub, campaign player, and interface, then gives the preview its own first-person controller and camera. On **Return to Cinderhold**, Main restores the same hub and campaign player state and camera. The expedition seed and generated scene are transient. The ordinary character checkpoint remains the owner of the saved inventory, cards, and progression. Check portal entry and return on a character as well as running the preview independently.

[CharacterSlots](../../game/script/save/character_slots.gd) translates zero-based slots 0–9 into `character_01` through `character_10` beneath `SaveStore.SAVE_DIRECTORY` (`user://checkpoints`). Give tests their own `main.save_directory` and `main.preferences_path` before adding Main to the tree. `main.save_enabled` is the persistence switch, and an isolated temporary directory is required when testing writes or reloading a slot. Avoid binding fixtures to personal characters.

[CharacterProgression](../../game/script/campaign/character_progression.gd) owns player level, XP, and attribute allocation. [CharacterStatistics](../../game/script/campaign/character_statistics.gd) stores the totals, recorded kills and deaths, and awarded achievement IDs. Keep generated names available for display while counting kills against the stable archetype.

### Bestiary discoveries

[Bestiary](../../game/script/catalogs/bestiary.gd) records discoveries by persistent archetype ID. The [Enemy Catalog](../../game/script/catalogs/enemy_catalog.gd) registers Boneworn Magus as ID 57. Existing discoveries in the reserved ID range 0–56 stay in the checkpoint, while the Bestiary displays active records. Lifetime kill counts from old saves also carry forward. Assign new archetype IDs after the active range. Use an isolated older slot with retired discoveries and lifetime kills to check loading, saving, and reopening. The pre-reset records are indexed in the [Enemy Roster Reference project](../../game_enemy_roster_reference/project.godot).

## Checkpoint format and failure handling

The [checkpoint decision](../decisions/0002-versioned-character-checkpoints.md) records the storage boundary and the rationale for retaining recoverable generations.

[SaveStore](../../game/script/save/save_store.gd) publishes append-only `RPGSAVE` checkpoints. The version-1 record uses `g-%020d-%s.save` filenames with a sequence and nonce. The writer serializes a bounded JSON payload, flushes a temporary file, verifies the staged contents, renames to a new generation in the same directory, verifies the published file, and retains three healthy generations. The reader verifies header, filename, SHA-256, and payload, then walks back from a damaged generation. A valid checkpoint with a future format version stops the read and prevents an older generation from being used for a replacement write.

Only JSON-compatible values belong in a checkpoint. The store caps files at 8 MiB and JSON nesting at 32, accepts finite numbers, and bounds integers to the exact JSON integer range (±9,007,199,254,740,991). Serialize RNG state as a string. Model durable state explicitly before saving it. Scene nodes, projectiles, timers, tweens, drag visuals, and pending input are runtime state.

`_save_now()` writes the character name, inventory, RNG state, vitals, bestiary, card deck, progression, and lifetime counters. It returns without writing for title/practice sessions, disabled saving, or an in-progress campaign setup. When a character saves from the Training Ground, the checkpoint uses the parked campaign vitals. `_save_and_quit()` saves before returning to title. The OS window close path saves before quitting and keeps the player in the game with a failure message if the write fails. Focus loss pauses gameplay when **Pause on focus loss** is enabled.

[WindowPreferences](../../game/script/services/window_preferences.gd) lives separately in `user://settings.cfg`. It stages and verifies updates and reads a backup if required. Startup can read the prior fullscreen preference as a fallback. `[general] pause_on_focus_loss` defaults to off if missing. The optional mouse-directed charge mode is stored under `[combat]` as `directional_charge` and defaults to off if missing. These preferences are shared by the title screen, character sessions, and practice. Weapon direction choices are session input state. Character selection and progression use their slot checkpoint.

Keep compatibility boundaries distinct. The checkpoint file format protects publication and parser compatibility. Item restoration and inventory layout migrations normalize previously saved records. Give new fields documented defaults, and test both the new write/read path and a representative prior payload.

[Item balance version 6](../../game/script/items/items.gd) refreshes defensive core values on existing catalogued gear from its base record and item level. Stored identity, tier, price, affixes and fixed legendary bonuses are carried into the refreshed item. The [campaign integration test](../../game/tests/integration.gd) loads a pre-v6 armor record and checks that a second restore produces the same result.

## Compatibility with retired areas

Older slots can contain an in-progress procedural expedition or Open World state. Loading one opens Cinderhold Refuge and restores permanent inventory, gold, attributes, XP, deck, bestiary, and lifetime history. Already claimed items and rewards remain part of the character. The checkpoint reader ignores retired area state, including local ground loot, quest and cache progress, and the outdoor clock. Temporary expedition keys are cleared on load. Former dungeon statistics stay in the saved history, and earned awards keep their points. The current menus omit retired dungeon goals and counters. The next ordinary save writes the current schema. Use an isolated older slot to check loading, saving, and reopening the new generation.

## Inventory, rewards, and trading

[Inventory](../../game/script/inventory/inventory.gd) owns item records and their occupancy through the existing spatial grid. The current pack is 12×6, the vendor grid baseline is 10×7, and the ten equipment slots include Belt and the locked Off Hand while using a two-hander. [StashInventory](../../game/script/inventory/stash_inventory.gd) contributes five independent 12×12 grids with stable `stash:0` through `stash:4` IDs. The snapshot reconstructs a recoverable layout for a carried item without changing live cursor ownership. Restoration stages and validates the replacement model before swapping it in. Keep compatibility for supported 10×7 and rotated legacy pack records through the existing migrations.

Backpack drag and click swaps use the same [cursor journal](../../game/script/inventory/backpack_cursor.gd). A successful swap detaches one backpack placement and keeps its item record available until the cursor settles. Cancelling either input route restores the journal. See the [inventory interaction tests](../../game/tests/inventory_revision.gd) for rollback and saves taken during a swap.

[PackSupplies](../../game/script/inventory/pack_supplies.gd) defines stackable crafting materials and the Scribe's Seal used for identification. Supplies use one cell and stack to 50. Crafting consumes their actual pack placements through the inventory transaction. The hub vendor is stocked at character creation and keeps its own catalog in the character checkpoint. Trade uses the shared pack model so currency, stock, and ownership commit together.

## Cards

[CardDeck](../../game/script/cards/card_deck.gd) owns permanent unlocks and the character's three-slot loadout. Saves and physical cards refer to the same stable IDs in the [card definitions](../../game/scenes/items/cards/definitions/). The [card catalogue](../../game/script/catalogs/card_catalog.gd) keeps the built-in loot order from [Loot Records](../../game/shared/catalogs/equipment/loot_records.tres) and appends new definitions by ID. Existing physical cards load using [CardItems](../../game/script/cards/card_items.gd) and can still be identified with a Scribe's Seal, moved, sold, or learned. Learning commits the unlock and consumes the item together.

The Training Ground opens a separate practice deck with all registered cards. **Training Only** records, including **Rime Seal**, appear in that deck and are excluded from campaign loot and permanent unlocks. Equip a card through **Pause → Training Deck**, then press Q during combat to choose it. The combat hand queues the choice for the physics update and restores normal input and time scale on close. Resetting practice refreshes the practice cards and clears their active effects. Returning to the hub restores the campaign character's deck and prior card effects.

## Verification

- [Campaign integration](../../game/tests/integration.gd) covers starting, loading, and saving isolated named characters. It also opens checksummed test slots with invalid inventory data through the title and verifies that the checkpoint survives and another character can still continue.
- [Training Ground](../../game/tests/training_ground.gd) checks the title practice equipment and the hub entry's campaign gear copy. [Deck cards](../../game/tests/deck_cards.gd) covers practice isolation, casting, and card loadouts.
- [Inventory revision](../../game/tests/inventory_revision.gd), [supplies](../../game/tests/inventory_supplies.gd), and [stash](../../game/tests/stash_inventory.gd) cover item ownership and compatibility.

Use a Godot 4.7 console executable with `--headless --path . --script res://tests/integration.gd` for the campaign fixture. Use a fresh character and a representative legacy slot for changed persistence. Check visible transitions through the actual Forward+ menus and interactions.
