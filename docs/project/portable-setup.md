# Portable workspace setup

## First launch on another Windows computer

The portable workspace is published on [`main`](https://github.com/FrankFloydus/godot_rpg_game/tree/main), the repository's default branch.

1. Install Git with Git LFS and **Godot 4.7 for Windows x86-64, standard single precision**. Use the console executable in a terminal. If it is outside `PATH`, bind its actual path to a session variable such as `$GodotConsole` and invoke it with `& $GodotConsole`.
2. Clone with `git clone https://github.com/FrankFloydus/godot_rpg_game.git` and open that checkout. Run `git lfs install --local`, `git lfs pull`, and `git lfs fsck` there. Confirm that Git shows `main` and that `game/`, `docs/`, `source_assets/`, and `codex/` are present.
3. Install Blender before opening [game/project.godot](../../game/project.godot). If Godot needs the path, set **Editor Settings → Filesystem → Import → Blender → Blender Path** to the Blender executable. This supports the direct Cinderhold architecture import. Import in the editor or run the commands below from the workspace. Keep the two Godot projects' user data separate. [Verification guide](engineering-and-verification.md) · [Archived project](../../game_enemy_roster_reference/project.godot)

```powershell
godot --headless --path game --import
godot --headless --path game --quit-after 20 -- --test-no-mouse-capture
godot --headless --path game --fixed-fps 60 --script res://tests/training_ground.gd
```

If the first Windows scan fails to register the native extension classes, open the editor once or run `godot --headless --editor --path game --quit-after 180`, then repeat import and startup. Inspect warnings and errors in the output as well as the process exit code. The bundled x64 DLLs are the normal runtime setup. Upstream C++ rebuild tooling is a separate install. [Native addon diagnostics](../../game/addons/godot-ai-system/docs/diagnostics-and-verification.md)

## Open the clone in Codex

Open the Git root in a current Codex client and review and trust the checkout. The repository provides skill discovery entries and a local plugin configured for the trusted project. [Codex setup and plugin fallback](../../codex/README.md)

Follow [Blender and Tripo setup](../../dependencies/blender/README.md) for a new authoring workstation. When the owner's private Blender 4.2 profile archive is present, restore and verify it after cloning. The current project name selects `%APPDATA%/Godot/app_userdata/godot_rpg_game` on Windows. The roster reference uses the separate `%APPDATA%/godot_rpg_game_enemy_roster_reference` folder. Transfer any needed game checkpoints separately from Git.

To continue the current material benchmark on another computer, open the [laptop handoff](../plans/active/2026-12-03-material-parity-handoff.md) with the matching checkout and its evidence package. It records steps to restore private Skyrim PNGs and resume real Blender node tests.

## Repository assets

- The [root `.gitattributes`](../../.gitattributes) normalizes text to LF and routes large models, Godot binary resources, images, fonts, media, native binaries, and DCC files through LFS. `.spp` and `.spsm` cover Painter, `.sbs` and `.sbsar` cover Designer, `.psd` and `.psb` cover Photoshop, and `.uasset` and `.umap` cover Unreal examples. Readable Godot `.tscn`, `.tres`, scripts, and metadata keep normal diffs. [Godot version control](https://docs.godotengine.org/en/stable/tutorials/best_practices/version_control_systems.html) · [Git LFS tracking](https://github.com/git-lfs/git-lfs/blob/main/docs/man/git-lfs-track.adoc)
- The [root `.gitignore`](../../.gitignore) covers both Godot caches, imported translation binaries, local credentials, hot-reload copies, recovery files, local saves, and build output directories. Version the runtime `.uid` and `.import` sidecars, intentional export presets, and shipped addon libraries. Keep the author's `.blend1` files local.
- LFS rules apply when files enter the index. The earlier committed history retains its original objects. Review a release commit in a fresh clone after pushing its LFS objects. The [project audit](project-audit.md) records the current publication boundary.
- The WAV LFS pattern covers both uppercase and lowercase extensions so case-sensitive clones hydrate the same audio as Windows.

## Optional authoring and research

Open the relevant files from [source_assets](../../source_assets/README.md) with a Blender release that can read them. Magus authoring uses Auto-Rig Pro tools for changes to its rig. The exported Godot scene and material are published independently. Painter, Designer, Photoshop, and UVPackmaster are authoring tools when the requested asset uses them. [Rigging guide](../art/humanoid-rigging.md) · [UV and texture authoring](../art/uv-and-texture-authoring.md)

The research notes describe local game installations, scratch outputs, external viewers, and Ghidra sessions. Treat those paths as evidence for the original investigation. Use the corresponding project guide for current behavior and verification. [Reference systems](../research/reference-game-systems.md) · [Weapon motion workflow](../combat/weapon-motion-reference.md)
