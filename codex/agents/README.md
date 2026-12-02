# Project subagents

The [project config](../../.codex/config.toml) registers each canonical TOML under [custom/](custom/). Open the trusted Git root in Codex and start a fresh session after changing the registry. Profiles inherit the parent session's model, permissions and available MCP servers. The [template](custom/TEMPLATE.md) shows how to add or review a profile.

| Profile | Use it for |
| --- | --- |
| [`rpg_generalist`](custom/rpg_generalist.toml) | Cross-domain tasks, owner discovery, integration and coordinated verification. |
| [`rpg_vfx`](custom/rpg_vfx.toml) | GPU particles, effect shaders, projectile presentation, beams, smoke, and first-person VFX. |
| [`rpg_animation`](custom/rpg_animation.toml) | Blender poses, Actions, locomotion, and animated sockets through Godot import. |
| [`rpg_rigging`](custom/rpg_rigging.toml) | Armatures, weights, deform chains, IK/FK, props and validated rig exports. |
| [`rpg_uv`](custom/rpg_uv.toml) | Anatomy-aware seams, UV charts, texel density, packing, distortion, and evaluation of automatic unwrap. |
| [`rpg_workbench`](custom/rpg_workbench.toml) | Designer workflows, data definitions, editors, simulation, and authoring persistence. |
| [`rpg_cpp_gdextension`](custom/rpg_cpp_gdextension.toml) | Native Godot extensions, ABI, resource and thread lifetimes, and C++ performance. |
| [`rpg_gdscript_plugins`](custom/rpg_gdscript_plugins.toml) | Typed GDScript, runtime systems, editor plugins, and their entry points and lifecycle. |
| [`rpg_godot_ui`](custom/rpg_godot_ui.toml) | Game and editor UI, shared theme, input and focus, accessibility, and layout. |

Name the role and use a [task brief](../../docs/plans/README.md#write-a-task-brief) for the assignment. For example, “Use `rpg_vfx` to review Life Drain smoke from the player's view. Read the current asset and approved references, reproduce the issue, and report findings with captured comparisons.” For coupled work, give one agent writes to each affected file, Resource, or Blender scene and collect independent reviews before integrating.

[Codex custom subagents](https://learn.chatgpt.com/docs/agent-configuration/subagents) · [Codex configuration reference](https://learn.chatgpt.com/docs/config-file/config-reference)
