# godot_rpg_game in Codex

Open the existing `godot_rpg_game` Git root as the project in Codex. Review the checkout, then mark the project trusted so Codex can load its project configuration. Start a new session after changing the setup. When several similarly named projects exist, check the project path and run `git rev-parse --show-toplevel` there. A chat attached to an older checkout reads that checkout's guides. The active root contains `.codex/config.toml`, `source_assets/`, and `game/project.godot`.

The [repository skill entries](../.agents/skills/) make the six skills discoverable directly from the checkout. The [project config](../.codex/config.toml) enables `godot-rpg-game@godot-rpg-game-local` in clients that support trusted project plugin configuration. The [repository marketplace](../.agents/plugins/marketplace.json) points to the [plugin package](plugins/godot-rpg-game/.codex-plugin/plugin.json). Codex can install or refresh configured local plugins when it refreshes the marketplace.

If the plugin shows as available without a local installation after opening the trusted project, run [the Windows setup script](Install-ProjectPlugin.ps1) from the Git root. It registers this checkout as the local marketplace and installs the project plugin through the Codex CLI. In the desktop app you can also open the Plugins Directory, choose **godot_rpg_game**, and install **godot_rpg_game**.

```powershell
./codex/Install-ProjectPlugin.ps1
```

If Codex already points to a different copy of the project, pass `-UseThisCheckout` to switch the local marketplace to the current checkout.

Git checkout copies these definitions. Discovery and installation run in Codex. The plugin bundles project skills. The [Blender and Tripo setup](../dependencies/blender/README.md) configures the separately installed authoring tools, including pinned source snapshots in the checkout.

| Skill | Use it for |
| --- | --- |
| [`$godot-rpg-game-workbench`](plugins/godot-rpg-game/skills/godot-rpg-game-workbench/SKILL.md) | Creating and tuning abilities, effects, cards, and gameplay records. Changing Workbench authoring, validation, or persistence. |
| [`$godot-rpg-game-blender-animation`](plugins/godot-rpg-game/skills/godot-rpg-game-blender-animation/SKILL.md) | Posing, contacts, strides, cloth, sockets, and animation publishing. |
| [`$godot-rpg-game-rigging`](plugins/godot-rpg-game/skills/godot-rpg-game-rigging/SKILL.md) | Reusing the humanoid rig, building creature rigs, and verifying deform exports. |
| [`$godot-rpg-game-uv`](plugins/godot-rpg-game/skills/godot-rpg-game-uv/SKILL.md) | Seams, UV charts, texel density, packing, and future automatic unwrap evaluation. |
| [`$godot-rpg-game-textures`](plugins/godot-rpg-game/skills/godot-rpg-game-textures/SKILL.md) | Approved texture references, texture reprojection, and PBR maps. |
| [`$godot-rpg-game-vfx`](plugins/godot-rpg-game/skills/godot-rpg-game-vfx/SKILL.md) | GPU particle authoring, smoke, beams, impact effects, and repeatable render checks. |

Edit procedures in `codex/plugins/godot-rpg-game/skills/`. Update the matching discovery entry when its name or description changes. Update the owning domain guide for project facts and record the affected files in the [documentation changelog](../docs/CHANGELOG.md). After importing a changed skill, verify that Codex can find it from the checkout and that the guide it opens matches the requested work.

For delegated work, use the [project subagents and authoring template](agents/README.md). A fresh chat opened at the trusted Git root loads the nine project-scoped profiles with GPT-6.2 Sol at Ultra reasoning. Select the permission mode for the parent chat before delegating. The project plugin installs the six skills, and the trusted project config registers the subagents.

[Codex skill discovery](https://developers.openai.com/codex/skills) · [Local plugin packaging and repository settings](https://developers.openai.com/plugins/build/plugins)
