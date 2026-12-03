# Project releases

Every published commit on the first-parent history of `main` that changes code gets a Git tag and a GitHub Release. A push can publish several releases in commit order. A merge on `main` is checked against its first parent, so the release represents the integrated change. [Release workflow](../../.github/workflows/publish-release.yml) · [Published releases](https://github.com/FrankFloydus/godot_rpg_game/releases)

## What triggers a release

The [publisher](../../tools/publish_release.py#L38) recognizes GDScript, shaders, GDExtensions, C#, C and C++, Python, shell and PowerShell scripts, JavaScript and TypeScript, Godot project and plugin configuration, and GitHub Actions workflow YAML. Additions, edits, renames, and deletions qualify. A commit containing documentation, media, or authored scene and Resource data qualifies when it also changes code. Each release includes the entire tracked project at that commit, including earlier documentation and art changes.

## Version and archive

- Start with `0.0.1`, then `0.0.2`, `0.0.3`, and so on. The publisher increments only the rightmost component of the bare `major.mid.minor` tag. The project owner sets a new major or middle version on request.
- Each release includes `godot_rpg_game-<version>.zip` containing the tracked project tree under `godot_rpg_game/`. The archive contains the committed game, editable sources, dependencies, and documentation. Actual Git LFS bytes replace pointer files. Files outside the index, such as local saves and caches, stay outside the archive.
- GitHub requires each release asset to be smaller than 2 GiB. If a ZIP reaches that limit, record the failure and agree on a packaging change. The workflow checks the archive size before reserving a tag. [GitHub release asset limits](https://docs.github.com/en/repositories/releasing-projects-on-github/about-releases#storage-and-bandwidth-quotas)

## Verify publication or retry

After a code push to `main`, wait for **Publish project releases** to complete. Confirm the Git tag resolves to the intended commit and the release has a downloadable project ZIP. The job verifies the server-side asset checksum before publishing the draft. It accepts both Windows and Unix line endings in the draft notes so a Windows-built draft can resume from Linux.

If publication is interrupted, rerun the workflow from `main` in Actions or with `gh workflow run publish-release.yml --ref main`. It resumes the latest incomplete version and processes later eligible commits in order. Review the failing log when size, LFS, Git tags, or permissions require attention. Keep existing published tags and assets intact.

The first pending Cinderhold commit, `93ddc58`, produced a hydrated ZIP of 2,439,372,923 bytes. The release workflow stopped before creating its tag. This commit holds later releases in the queue until the packaging can satisfy the per-asset size limit. [Failed release run](https://github.com/FrankFloydus/godot_rpg_game/actions/runs/47203565172)

Run `python -B -m unittest discover -s tools/tests -v` before editing the publisher. [Release tool fixtures](../../tools/tests/test_publish_release.py)
