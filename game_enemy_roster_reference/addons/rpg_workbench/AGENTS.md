# RPG Workbench agent guide

Read the [project agent guide](../../AGENTS.md) and [Workbench and runtime data](../../docs/agents/workbench-and-data.md) before changing this addon.

- Register editing routes by entity in [the catalogue](workbench_catalog.gd). Resolve the same source the runtime consumes. Use [the Workbench resource form](workbench_resource_form.gd) or a specialized Workbench form for typed edits.
- Keep drafts and persisted resources distinct, and keep hash conflict detection, owned subresource tracking, validation, cache refresh, and disk readback in [the Workbench window](workbench_window.gd). Preserve stable record IDs and read-only fields.
- Read enemy ability links from the packed scene. Open external resources in the linked editor with the owner still selected. Key the draft by its canonical path across every route.
- Use typed deliveries and cue modes for ability authoring. Reuse shared resources through links and use **Copy here** for owned variations. Save owned variants with their parent draft. Open authored scenes in Godot and restore the Workbench draft when its window is reopened.
- **Ground Barrage** exposes meteor timing and tracking. **Barrage Scenes** holds the controller and the warning, flight, and impact assets.
- **Audition cue** uses the authored clip variations and pitch through [Sound Cue](../../data/audio/sound_cue.gd) in the editor. Its monitoring volume is reduced. Save a locally created cue and its clips with the resource that owns it.
- Give each property a descriptive tooltip on its label and control. Describe the gameplay consequence and units in the Resource documentation or [Workbench property help](workbench_property_help.gd).
- Use scene links to open node structure and authored animation. Treat scene/model previews as inspection. Verify real behavior at the runtime consumer.
- For editable-value changes, exercise the actual editor control, Save, the serialized file, and Reload. Use an isolated copy for destructive test edits. Check a fresh game process where the value is consumed.
- Update [Workbench and runtime data](../../docs/agents/workbench-and-data.md) and any other affected agent docs in the same change when adding, changing, or removing a category, editor, validation rule, source route, preview, or authoring workflow.
