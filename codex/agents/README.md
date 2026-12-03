# Project subagents

The [project config](../../.codex/config.toml) registers each canonical TOML under [custom/](custom/). Open the trusted Git root in Codex and start a fresh chat after changing the registry. All nine profiles use GPT-6.2 Sol with Ultra reasoning. Profiles inherit the current parent turn's permission mode and available MCP servers. Choose **Full Access** in the project chat before delegating an assignment that needs it. That setting applies to the whole turn, including its parent session and any subagents it spawns. The [template](custom/TEMPLATE.md) shows how to add or review a profile.

| Profile | Use it for |
| --- | --- |
| [`rpg_generalist`](custom/rpg_generalist.toml) | Cross-domain tasks, Tripo equipment production, texture and concept finish, owner discovery, integration, and coordinated verification. |
| [`rpg_vfx`](custom/rpg_vfx.toml) | GPU particles, effect shaders, projectile presentation, beams, smoke, and first-person VFX. |
| [`rpg_animation`](custom/rpg_animation.toml) | Blender poses, Actions, locomotion, and animated sockets through Godot import. |
| [`rpg_rigging`](custom/rpg_rigging.toml) | Armatures, weights, deform chains, IK/FK, props and validated rig exports. |
| [`rpg_uv`](custom/rpg_uv.toml) | Anatomy-aware seams, UV charts, texel density, packing, distortion, and evaluation of automatic unwrap. |
| [`rpg_workbench`](custom/rpg_workbench.toml) | Designer workflows, data definitions, editors, simulation, and authoring persistence. |
| [`rpg_cpp_gdextension`](custom/rpg_cpp_gdextension.toml) | Native Godot extensions, ABI, resource and thread lifetimes, and C++ performance. |
| [`rpg_gdscript_plugins`](custom/rpg_gdscript_plugins.toml) | Typed GDScript, runtime systems, editor plugins, and their entry points and lifecycle. |
| [`rpg_godot_ui`](custom/rpg_godot_ui.toml) | Game and editor UI, shared theme, input and focus, accessibility, and layout. |

Name the role and use a [task brief](../../docs/plans/README.md#write-a-task-brief) for the assignment. For example, “Use `rpg_vfx` to review Life Drain smoke from the player's view. Read the current asset and approved references, reproduce the issue, and report findings with captured comparisons.” For coupled work, give one agent writes to each affected file, Resource, or Blender scene and collect independent reviews before integrating.

For a [Tripo equipment mesh handoff](../../docs/art/equipment-production.md), the receiving agent owns the path from the downloaded mesh to a fitted, textured, verified asset in Godot. Delegate only the work the item needs. Assign one writer to any shared Blender source, and coordinate specialist handoffs before writing to it again. Keep routine production and verification with the agents. Assign gameplay integration when the user requests it.

For a project texture or material revision, use the generalist with the [texture skill](../plugins/godot-rpg-game/skills/godot-rpg-game-textures/SKILL.md) and [material finish workflow](../../docs/art/equipment-texture-style.md#default-microdetail-policy). Name the intended finish, the exact texture change, and the approved features that need to survive the edit.

[Codex custom subagents](https://learn.chatgpt.com/docs/agent-configuration/subagents) · [Codex configuration reference](https://learn.chatgpt.com/docs/config-file/config-reference)
