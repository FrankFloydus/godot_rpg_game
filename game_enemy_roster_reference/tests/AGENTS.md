# Test guidance

Read the [root agent guide](../AGENTS.md) and [engineering and verification](../docs/agents/engineering-and-verification.md) before editing test scripts.

- Tests are Godot SceneTree scripts. From project root, run `godot --headless --path . --script res://tests/<name>.gd` for a headless gameplay fixture. Use the native Forward+ route when the script or acceptance criteria require rendering, GUI input, or pixel sampling.
- For new or revised enemies, run the [live roster fixture](new_creature_roster.gd) in Forward+ when motion or warnings change. Run the [timeline fixture](combat_timeline_editing.gd) after editing anticipation, strike, or a gap between the two poses. The [ragdoll fixture](enemy_ragdoll.gd) sizes the synthetic floor to cover the full registered roster. Keep edge clearance when adding new spawn arrangements.
- Use [Natural Expeditions](natural_dungeon_preview.gd) for seed repeatability, terrain clearance, first-person traversal, selector, and exit interaction. Run it at a fixed 60 Hz headless. Use Forward+ with `-- --capture-dir=<existing-directory>` for player-view evidence.
- Use the normal game or editor entry point where the behavior crosses subsystems. Cover the observed action, result, and failed or repeated cases that could regress. Keep input timing, seeded layouts, and scratch data deterministic where practical.
- Keep test writes in isolated fixture directories. Use fresh mounts for persistence checks. Verify the failure actually reproduces and the final test exercises the fix.
- Inspect the output and assertions in addition to the process exit status. State sample size and renderer when reporting a visual check, simulation or benchmark.
- Update the affected guides when a test is added, changed, moved, or removed. Update the command examples and coverage notes that refer to it.
