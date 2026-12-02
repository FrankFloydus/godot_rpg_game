"""Publish each pending code commit on the main line as a GitHub Release."""

import argparse
import hashlib
import json
import os
from pathlib import Path, PurePosixPath
import re
import shutil
import stat
import subprocess
from tempfile import TemporaryDirectory
from zipfile import ZIP_DEFLATED, ZipFile, ZipInfo


VERSION = re.compile(r"(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)")
CODE_SUFFIXES = {
    ".gd", ".gdshader", ".gdshaderinc", ".gdextension", ".cs",
    ".c", ".cc", ".cpp", ".cxx", ".h", ".hh", ".hpp", ".hxx", ".inl",
    ".py", ".ps1", ".sh", ".bash", ".bat", ".cmd", ".js", ".ts",
}
LFS_HEADER = b"version https://git-lfs.github.com/spec/v1\n"
MAX_RELEASE_ASSET_BYTES = 2 * 1024**3


def command(*args: str, cwd: Path | None = None, capture: bool = True) -> bytes:
    return subprocess.run(
        args, cwd=cwd, check=True, stdout=subprocess.PIPE if capture else None,
    ).stdout


def git(*args: str, cwd: Path | None = None) -> str:
    return command("git", *args, cwd=cwd).decode("utf-8").strip()


def is_code_path(path: str) -> bool:
    file = PurePosixPath(path.lower())
    return (
        file.suffix in CODE_SUFFIXES
        or file.name in {"project.godot", "plugin.cfg"}
        or (
            file.parts[:2] == (".github", "workflows")
            and file.suffix in {".yml", ".yaml"}
        )
    )


def eligible_commits(base: str, tip: str) -> list[str]:
    commits = git("rev-list", "--first-parent", "--reverse", f"{base}..{tip}").splitlines()
    eligible = []
    for commit in commits:
        # Comparing both path sets exposes old and new names for renames.
        paths = command("git", "diff", "--name-only", "--no-renames", "-z", f"{commit}^1", commit)
        if any(is_code_path(path.decode("utf-8")) for path in paths.split(b"\0") if path):
            eligible.append(commit)
    return eligible


def version_parts(version: str) -> tuple[int, int, int]:
    match = VERSION.fullmatch(version)
    if not match:
        raise ValueError(f"Expected a numeric major.mid.minor tag, got {version!r}")
    major, mid, minor = (int(part) for part in match.groups())
    return major, mid, minor


def next_version(version: str | None) -> str:
    major, mid, minor = version_parts(version) if version is not None else (0, 0, 0)
    return f"{major}.{mid}.{minor + 1}"


def archive_name(version: str) -> str:
    return f"godot_rpg_game-{version}.zip"


def archive_checkout(checkout: Path, destination: Path) -> int:
    entries = command("git", "ls-files", "--stage", "-z", cwd=checkout).split(b"\0")
    count = 0
    with ZipFile(destination, "w", compression=ZIP_DEFLATED) as archive:
        for entry in filter(None, entries):
            header, raw_path = entry.split(b"\t", 1)
            mode, oid, stage = header.split()
            name = raw_path.decode("utf-8")
            if stage != b"0":
                raise ValueError(f"Unmerged file in release: {name}")
            member = ZipInfo(f"godot_rpg_game/{name}")
            member.create_system = 3
            member.external_attr = int(mode, 8) << 16
            member.compress_type = ZIP_DEFLATED
            if mode == b"120000":
                target = command("git", "cat-file", "blob", oid.decode("ascii"), cwd=checkout)
                archive.writestr(member, target)
            elif stat.S_ISREG(int(mode, 8)):
                source = checkout / name
                member.file_size = source.stat().st_size
                with source.open("rb") as stream:
                    first_line = stream.readline(len(LFS_HEADER) + 2).rstrip(b"\r\n")
                    if first_line == LFS_HEADER.rstrip(b"\n"):
                        raise ValueError(f"Unhydrated Git LFS pointer: {name}")
                    stream.seek(0)
                    with archive.open(member, "w") as output:
                        shutil.copyfileobj(stream, output, length=1024**2)
            else:
                raise ValueError(f"Unsupported Git entry {mode.decode('ascii')}: {name}")
            count += 1
    return count


def build_archive(commit: str, directory: Path, destination: Path) -> None:
    checkout = directory / "checkout"
    if checkout.resolve().parent != directory:
        raise ValueError("Invalid temporary checkout path")
    command(
        "git", "-c", "filter.lfs.smudge=", "-c", "filter.lfs.process=",
        "-c", "filter.lfs.required=false",
        "worktree", "add", "--detach", "--quiet", str(checkout), commit, capture=False,
    )
    try:
        command("git", "lfs", "pull", "origin", cwd=checkout, capture=False)
        command("git", "lfs", "fsck", "--objects", "--pointers", cwd=checkout, capture=False)
        count = archive_checkout(checkout, destination)
    finally:
        command("git", "worktree", "remove", "--force", str(checkout), capture=False)
    size = destination.stat().st_size
    print(f"Packaged {count} tracked files from {commit} ({size:,} bytes).", flush=True)
    if size >= MAX_RELEASE_ASSET_BYTES:
        raise ValueError(f"ZIP is {size:,} bytes. GitHub requires assets below 2 GiB.")


def release_records(repo: str) -> dict[str, dict]:
    pages = json.loads(command("gh", "api", "--paginate", "--slurp", f"repos/{repo}/releases?per_page=100"))
    return {release["tag_name"]: release for page in pages for release in page}


def uploaded_asset(release: dict, version: str) -> dict | None:
    return next(
        (asset for asset in release["assets"] if asset["name"] == archive_name(version)),
        None,
    )


def verify_asset(release: dict, version: str, commit: str) -> bool:
    notes = (release.get("body") or "").replace("\r\n", "\n")
    digest = re.search(r"^ZIP SHA-256 `([a-f0-9]{64})`\.$", notes, re.MULTILINE)
    asset = uploaded_asset(release, version)
    return bool(
        f"Source commit `{commit}`." in notes
        and digest
        and asset
        and asset["state"] == "uploaded"
        and 0 < asset["size"] < MAX_RELEASE_ASSET_BYTES
        and asset.get("digest") == f"sha256:{digest[1]}"
    )


def archive_digest(destination: Path) -> str:
    digest = hashlib.sha256()
    with destination.open("rb") as stream:
        for chunk in iter(lambda: stream.read(1024**2), b""):
            digest.update(chunk)
    return digest.hexdigest()


def publish_release(repo: str, version: str, commit: str, release: dict | None, tag_exists: bool) -> None:
    if release and not release["draft"]:
        if not verify_asset(release, version, commit):
            raise ValueError(f"Published release {version} has an unexpected source or ZIP.")
        return

    if not release or not verify_asset(release, version, commit):
        with TemporaryDirectory(prefix="godot-rpg-release-") as work:
            directory = Path(work).resolve()
            destination = directory / archive_name(version)
            build_archive(commit, directory, destination)
            digest = archive_digest(destination)
            subject = git("show", "-s", "--format=%s", commit)
            notes = directory / "notes.md"
            notes.write_text(
                f"Source commit `{commit}`.\n\nZIP SHA-256 `{digest}`.\n\n{subject}\n",
                encoding="utf-8",
            )
            if not tag_exists:
                command("git", "tag", version, commit, capture=False)
                command("git", "push", "origin", f"refs/tags/{version}:refs/tags/{version}", capture=False)
            if not release:
                command(
                    "gh", "release", "create", version, "--repo", repo, "--draft", "--verify-tag",
                    "--title", version, "--notes-file", str(notes), capture=False,
                )
            else:
                command(
                    "gh", "release", "edit", version, "--repo", repo, "--notes-file", str(notes),
                    capture=False,
                )
            clobber = ["--clobber"] if release and uploaded_asset(release, version) else []
            command(
                "gh", "release", "upload", version, str(destination), "--repo", repo, *clobber,
                capture=False,
            )
            uploaded = release_records(repo).get(version)
            if not uploaded or not verify_asset(uploaded, version, commit):
                raise ValueError(f"GitHub could not verify the uploaded ZIP for {version}.")

    command("gh", "release", "edit", version, "--repo", repo, "--draft=false", "--latest", capture=False)
    published = release_records(repo).get(version)
    if not published or published["draft"] or not verify_asset(published, version, commit):
        raise ValueError(f"GitHub could not verify published release {version}.")


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--repo", required=True, help="GitHub owner/repository")
    parser.add_argument("--baseline", required=True, help="Commit preceding the release policy")
    parser.add_argument("--tip", default="HEAD", help="Current main commit")
    args = parser.parse_args()
    if not re.fullmatch(r"[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+", args.repo):
        parser.error("--repo must be owner/repository")
    os.chdir(git("rev-parse", "--show-toplevel"))
    tip = git("rev-parse", "--verify", f"{args.tip}^{{commit}}")
    history = set(git("rev-list", "--first-parent", tip).splitlines())
    base = git("rev-parse", "--verify", f"{args.baseline}^{{commit}}")
    if base not in history:
        raise ValueError("Release baseline must appear on the first-parent history of main.")

    tags = [tag for tag in git("tag", "--list").splitlines() if VERSION.fullmatch(tag)]
    version = max(tags, key=version_parts, default=None)
    releases = release_records(args.repo)
    if version is not None:
        base = git("rev-parse", "--verify", f"refs/tags/{version}^{{commit}}")
        if base not in history:
            raise ValueError(f"Latest version {version} must tag a commit on main.")
        publish_release(args.repo, version, base, releases.get(version), tag_exists=True)
    for commit in eligible_commits(base, tip):
        version = next_version(version)
        if version in releases:
            raise ValueError(f"Release {version} exists without its expected Git tag.")
        publish_release(args.repo, version, commit, release=None, tag_exists=False)


if __name__ == "__main__":
    main()
