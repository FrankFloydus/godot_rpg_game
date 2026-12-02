# Godot_RPG_Game UI agent guide

Applies to the [ui directory](../../game/scenes/ui/).

Read the [project agent guide](../project/game-guide.md), then the [UI and inventory reference](ui-and-inventory.md). The reference maps the production scene, game session, model, appearance resources, input, and affected tests.

- Keep each screen's scene, controller, and dedicated art in its own package. Use [shared UI](../../game/shared/ui/) for reusable widgets, templates, and themes. Preserve scene-unique bindings, scroll behavior, and keyboard focus. Keep gameplay state and persistence with the existing model and session.
- Use [the shared theme](../../game/shared/ui/theme/rpg_gear_theme.tres) and [MenuFrame](../../game/shared/ui/theme/menu_frame.gd) for menu chrome. Use [the inventory appearance painter](../../game/shared/ui/inventory/inventory_appearance.gd) for placed-item and placement states in both the game and the Workbench.
- Route inventory changes through [Inventory](../../game/script/inventory/inventory.gd). Keep hover, click carry, and native drag in their UI adapters. Match placement previews to the real commit, preserve concealed information, and preserve source ownership through cancellation, failed fits, and save/restore.
- For layout and interactive changes, use the real game and check pointer input, keyboard focus, modal return, and the affected view at normal and compact sizes. Run the focused suites in the reference. Use a native renderer for pixel and appearance verification.
- Update the relevant agent reference and nearest guide in the same task whenever you add, change, or remove UI features, scenes, input, data ownership, appearance rules, or verification workflows.
