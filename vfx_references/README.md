# VFX references

Put reusable examples of the project's visual effects here. The [particle authoring skill](../codex/plugins/godot-rpg-game/skills/godot-rpg-game-vfx/SKILL.md) checks this folder for relevant examples when authoring or reviewing an effect. Keep inputs specific to one creature, ability, or prop with that asset in [source_assets](../source_assets/README.md).

| What to add | Example |
| --- | --- |
| Particle textures | Smoke and spark sprites, masks, flow textures, and flipbook atlases. Give flipbooks their grid, frame order, frame rate, and alpha convention. |
| Motion and framing | A PNG, short video, or frame sequence. Include the view angle and what to evaluate, such as silhouette, emission, swirl, impact, or fade. |
| Unreal Niagara examples | A `.uasset` and any dependencies needed to open it. Include the Unreal version, screenshots of the emitter stack and renderer, and a short in-game capture. Rendered examples and parameter screenshots are useful when the original project is unavailable. |

Use descriptive filenames or one small subfolder per effect. A short Markdown note can say which aspects of the example are approved and which are experimental. Supply source assets you have rights to use and share. Examples here guide original Godot effects and stay outside Godot's `res://` import tree.

The [VFX section](../docs/art/world-and-assets.md#vfx-and-audio-boundaries) documents the project's renderers, effect owners and live verification. [Niagara documentation](https://dev.epicgames.com/documentation/en-us/unreal-engine/creating-visual-effects-in-niagara-for-unreal-engine)
