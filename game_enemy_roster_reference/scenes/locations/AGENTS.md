# Locations agent guide

Read [World and assets](../../docs/agents/world-and-assets.md) before changing the Hub, Training Ground, editor dungeon study, placement, or world VFX. Read [Campaign and saves](../../docs/agents/campaign-and-saves.md) before changing character state or saved interactions.

- Keep each location's scene, construction scripts, dedicated props, art, and sound in its own package. Put reusable architecture, portals, water, and props in [shared world](../../shared/world/). Follow changes through collision, navigation, and live interaction.
- Use the [Dungeon Preview scene](dungeon_preview/dungeon_preview.tscn) for layout and socket experiments. Check both seed controls in the editor, then use **F6** to verify room and connector clearance with the first-person player.
- Use [Natural Expedition Preview](natural_dungeon/natural_dungeon_preview.tscn) for the cave, fen, and canyon prototypes. Read [natural expedition authoring](../../docs/agents/world-and-assets.md#natural-expeditions-prototype) before modifying a biome, the generator contract, atmospheric presets, or the portal preview. Keep the terrain and collision aligned at player scale across several seeds.
- Preserve the named markers and entry or exit transforms these scenes use unless the task changes them. Keep approaches to merchants, the stash, portals, and training stations traversable.
- Fit props to their supporting geometry and leave space to approach. Register solid training obstacles with the existing navigation owner.
- Keep visible masonry matte and textured. Check level transitions, lighting, moving particles, and floor/ceiling joins in Forward+ at player eye height. Treat a headless layout pass as structural evidence.
- For every addition, change, or removal, update the affected ownership and verification guidance in the same task. Update the [model catalogue](../../MODEL_CATALOGUE.md) for model assets and the neighboring agent guide when a contract crosses directories.
