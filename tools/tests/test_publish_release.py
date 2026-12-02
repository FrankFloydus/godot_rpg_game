"""Regression checks for release selection and archives in disposable Git repositories."""

import importlib.util
import os
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch
from zipfile import ZipFile


MODULE_PATH = Path(__file__).resolve().parents[1] / "publish_release.py"
SPEC = importlib.util.spec_from_file_location("publish_release", MODULE_PATH)
if SPEC is None or SPEC.loader is None:
    raise ImportError(f"Cannot load release publisher at {MODULE_PATH}")
publish_release = importlib.util.module_from_spec(SPEC)
sys.modules[SPEC.name] = publish_release
SPEC.loader.exec_module(publish_release)


class GitRepositoryTests(unittest.TestCase):
    def setUp(self):
        temporary = tempfile.TemporaryDirectory()
        self.addCleanup(temporary.cleanup)
        self.root = Path(temporary.name)
        self.addCleanup(os.chdir, Path.cwd())
        os.chdir(self.root)

        git_env = {key: value for key, value in os.environ.items() if not key.startswith("GIT_")}
        git_env.update(
            GIT_CONFIG_NOSYSTEM="1",
            GIT_CONFIG_GLOBAL=str(self.root / "empty-global-config"),
            GIT_AUTHOR_NAME="Release Test",
            GIT_AUTHOR_EMAIL="release-test@example.invalid",
            GIT_AUTHOR_DATE="2024-01-01T00:00:00+00:00",
            GIT_COMMITTER_NAME="Release Test",
            GIT_COMMITTER_EMAIL="release-test@example.invalid",
            GIT_COMMITTER_DATE="2024-01-01T00:00:00+00:00",
        )
        git_context = patch.dict(os.environ, git_env, clear=True)
        git_context.start()
        self.addCleanup(git_context.stop)
        self.git("init", "--quiet", "--template=", "--initial-branch=main")

    @staticmethod
    def git(*args):
        return subprocess.check_output(("git", *args), text=True).strip()

    @staticmethod
    def write(path, content):
        file_path = Path(path)
        file_path.parent.mkdir(parents=True, exist_ok=True)
        file_path.write_bytes(content if isinstance(content, bytes) else content.encode("utf-8"))

    def commit(self, title):
        self.git("add", "--all")
        self.git("commit", "--quiet", "-m", title)
        return self.git("rev-parse", "HEAD")


class EligibleCommitsTests(GitRepositoryTests):
    def test_selects_all_pending_code_commits_in_order(self):
        self.write("game/script/combat/hit_effects.gd", "extends RefCounted\n")
        base = self.commit("Already released")
        self.write("docs/workbench/authoring.md", "Opening the editor\n")
        self.commit("Update guide")
        self.write("game/script/combat/hit_effects.gd", "extends RefCounted\nvar effects = []\n")
        self.write("docs/workbench/authoring.md", "Opening and saving in the editor\n")
        mixed = self.commit("Update effect handling and guide together")
        self.write("game/scenes/game/main.tscn", "[gd_scene format=3]\n")
        self.commit("Add an authored scene")
        self.write("game/shared/shaders/fog.gdshader", "shader_type spatial;\n")
        code = self.commit("Add the fog shader")
        self.write("docs/CHANGELOG.md", "Record the changes\n")
        tip = self.commit("Update changelog")

        self.assertEqual(publish_release.eligible_commits(base, tip), [mixed, code])

    def test_docs_only_range_is_ineligible(self):
        self.write("AGENTS.md", "Project guidance\n")
        self.write("docs/old-guide.md", "Old guidance\n")
        base = self.commit("Existing guides")
        self.git("mv", "docs/old-guide.md", "docs/guide.md")
        self.commit("Move guide")
        Path("docs/guide.md").unlink()
        self.write("AGENTS.md", "Updated project guidance\n")
        tip = self.commit("Consolidate documentation")

        self.assertEqual(publish_release.eligible_commits(base, tip), [])

    def test_deleted_code_path_qualifies(self):
        code_path = "game/script/combat/obsolete effect.gd"
        self.write(code_path, "extends RefCounted\n")
        base = self.commit("Existing code")
        Path(code_path).unlink()
        tip = self.commit("Delete unused script")

        self.assertEqual(publish_release.eligible_commits(base, tip), [tip])

    def test_rename_checks_both_old_and_new_paths(self):
        self.write("game/script/combat/old example.gd", "extends RefCounted\nvar old = true\n")
        self.write("docs/new example.md", "extends RefCounted\nvar old = false\n")
        base = self.commit("Existing script and documented example")
        self.git("mv", "game/script/combat/old example.gd", "docs/old example.md")
        to_docs = self.commit("Move script out of the game")
        self.git("mv", "docs/new example.md", "game/script/combat/new example.gd")
        from_docs = self.commit("Move example into the game")

        for commit in (to_docs, from_docs):
            with self.subTest(commit=commit):
                change = self.git("diff-tree", "--no-commit-id", "--name-status", "-r", "-M", commit)
                self.assertTrue(change.startswith("R100\t"), change)
        self.assertEqual(publish_release.eligible_commits(base, from_docs), [to_docs, from_docs])

    def test_merge_counts_only_the_main_commit_for_side_branch_code(self):
        self.write("docs/guide.md", "Existing guidance\n")
        base = self.commit("Existing guide")
        self.git("switch", "--quiet", "--create", "feature")
        self.write("game/script/combat/hit_effects.gd", "extends RefCounted\n")
        self.commit("Add effect handling on feature branch")
        self.git("switch", "--quiet", "main")
        self.write("docs/guide.md", "Updated guidance\n")
        self.commit("Update guide on main")
        self.git("merge", "--quiet", "--no-ff", "-m", "Merge combat feature", "feature")
        tip = self.git("rev-parse", "HEAD")

        self.assertEqual(publish_release.eligible_commits(base, tip), [tip])


class ArchiveCheckoutTests(GitRepositoryTests):
    def test_archives_only_tracked_files_under_project_root(self):
        tracked = {
            ".gitignore": b"game/.godot/\n",
            "docs/guide.md": b"Project documentation\n",
            "game/project.godot": b"config_version=5\n",
            "game/models/example model.glb": b"glTF\x02\x00\xff",
        }
        for path, content in tracked.items():
            self.write(path, content)
        self.commit("Track the project sources and asset")
        self.write("game/.godot/editor-cache", "Ignored by the project\n")
        self.write("local-notes.txt", "Untracked scratch notes\n")
        destination = self.root / "release.zip"

        self.assertEqual(publish_release.archive_checkout(self.root, destination), len(tracked))
        with ZipFile(destination) as archive:
            expected = {f"godot_rpg_game/{path}": content for path, content in tracked.items()}
            self.assertCountEqual(archive.namelist(), expected.keys())
            for name, content in expected.items():
                self.assertEqual(archive.read(name), content)

    def test_rejects_lfs_pointer_with_lf_or_crlf(self):
        path = "game/models/unhydrated.glb"
        pointer_lines = (
            b"version https://git-lfs.github.com/spec/v1",
            b"oid sha256:" + b"0" * 64,
            b"size 1024",
            b"",
        )
        destination = self.root / "release.zip"
        for label, newline in (("LF", b"\n"), ("CRLF", b"\r\n")):
            with self.subTest(line_ending=label):
                self.write(path, newline.join(pointer_lines))
                self.commit(f"Track the {label} pointer fixture")
                with self.assertRaisesRegex(ValueError, "Unhydrated Git LFS pointer: game/models/unhydrated\\.glb"):
                    publish_release.archive_checkout(self.root, destination)


class CodePathTests(unittest.TestCase):
    def test_code_and_executable_configuration_paths(self):
        for path in (
            "game/script/combat/hit_effects.gd",
            "game/shared/shaders/fog.gdshader",
            "game/shared/shaders/fog.gdshaderinc",
            "game/addons/native/bridge.cpp",
            "game/addons/native/bridge.gdextension",
            "game/addons/workbench/plugin.cfg",
            "game/project.godot",
            "game_enemy_roster_reference/project.godot",
            "tools/publish_release.py",
            "codex/Install-ProjectPlugin.ps1",
            ".github/workflows/publish-release.yml",
        ):
            with self.subTest(path=path):
                self.assertTrue(publish_release.is_code_path(path))

    def test_documentation_and_authored_data_paths(self):
        for path in (
            "AGENTS.md",
            "docs/CHANGELOG.md",
            "codex/plugins/rpg/skills/workbench/SKILL.md",
            "game/scenes/game/main.tscn",
            "game/shared/combat/effects/chilled.tres",
            "game/textures/stone.png",
            ".github/ISSUE_TEMPLATE/bug.yml",
        ):
            with self.subTest(path=path):
                self.assertFalse(publish_release.is_code_path(path))


class VersionTests(unittest.TestCase):
    def test_initial_version(self):
        self.assertEqual(publish_release.next_version(None), "0.0.1")

    def test_patch_increment_preserves_major_and_minor(self):
        self.assertEqual(publish_release.next_version("1.2.9"), "1.2.10")

    def test_explicit_version_requires_a_bare_three_part_tag(self):
        for version in ("", "1.2", "v1.2.3", "1.2.3-beta"):
            with self.subTest(version=version):
                with self.assertRaises(ValueError):
                    publish_release.next_version(version)


class ReleaseVerificationTests(unittest.TestCase):
    def test_verifies_uploaded_asset_with_windows_release_notes(self):
        commit = "1" * 40
        digest = "2" * 64
        release = {
            "body": f"Source commit `{commit}`.\r\n\r\nZIP SHA-256 `{digest}`.\r\n",
            "assets": [{
                "name": "godot_rpg_game-0.0.1.zip",
                "state": "uploaded",
                "size": 1981506029,
                "digest": f"sha256:{digest}",
            }],
        }

        self.assertTrue(publish_release.verify_asset(release, "0.0.1", commit))
        release["assets"][0]["digest"] = "sha256:" + "3" * 64
        self.assertFalse(publish_release.verify_asset(release, "0.0.1", commit))


if __name__ == "__main__":
    unittest.main()
