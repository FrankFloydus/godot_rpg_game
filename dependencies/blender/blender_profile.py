"""Transfer an owner's private Blender 4.2 profile between Windows machines."""

import argparse
from datetime import datetime
import json
import os
from pathlib import Path, PurePosixPath
import re
import shutil
import stat
import subprocess
from tempfile import TemporaryDirectory
from zipfile import ZIP_DEFLATED, ZipFile


CONFIG_FILES = {"config/userpref.blend", "config/startup.blend"}
PACKAGE_DIRECTORIES = ("scripts/addons", "scripts/presets", "extensions")
PROFILE_HEADER = b"BLENDER-v402"
MODULE_NAME = re.compile(r"[A-Za-z0-9_][A-Za-z0-9_.-]*")


def files_beneath(path: Path):
    for candidate in sorted(path.rglob("*")) if path.is_dir() else [path]:
        parts = candidate.relative_to(path.parent).parts
        if candidate.is_file() and not candidate.is_symlink() and not any(
            part in {"__pycache__", ".git", ".cache", ".blender_ext"} for part in parts
        ) and candidate.suffix.lower() not in {".pyc", ".log", ".tmp"}:
            yield candidate


def export_profile(profile: Path, bundle: Path, addon_list: Path) -> None:
    modules = json.loads(addon_list.read_text(encoding="utf-8-sig"))
    if not isinstance(modules, list) or not all(isinstance(item, str) and MODULE_NAME.fullmatch(item) for item in modules):
        raise ValueError("The add-on list must be a JSON array of Blender module names.")
    if (profile / "config/userpref.blend").read_bytes()[:12] != PROFILE_HEADER:
        raise ValueError("Select a saved Blender 4.2 Windows preference file.")
    paths = [profile / name for name in sorted(CONFIG_FILES)]
    paths.extend(files_beneath(profile / "scripts/presets"))
    modules_with_files = []
    for module in sorted(set(modules)):
        if module.startswith("bl_ext."):
            parts = module.split(".")
            if len(parts) != 3 or not all(part and part not in {".", ".."} for part in parts):
                raise ValueError(f"Invalid Blender extension module: {module}")
            candidates = [profile / "extensions" / parts[1] / parts[2]]
        else:
            base = profile / "scripts/addons"
            candidates = [base / module, base / f"{module}.py"]
        for package in candidates:
            if package.exists():
                paths.extend(files_beneath(package))
                modules_with_files.append(module)
                break

    bundle.parent.mkdir(parents=True, exist_ok=True)
    with ZipFile(bundle, "x", compression=ZIP_DEFLATED) as archive:
        for path in sorted(set(paths)):
            if path.is_file():
                archive.write(path, path.relative_to(profile).as_posix())
        archive.writestr("addon-modules.json", json.dumps({"enabled": modules, "bundled": modules_with_files}, indent=2))
    print(f"Created {bundle} with {len(modules_with_files)} locally installed add-ons and extensions.")
    print("Provided by Blender or installed separately: " + ", ".join(sorted(set(modules) - set(modules_with_files))))


def verify_bundle(archive: ZipFile) -> list[str]:
    members = []
    seen = set()
    for info in archive.infolist():
        name = info.filename
        path = PurePosixPath(name)
        if (
            path.is_absolute()
            or any(part in {"", ".", ".."} for part in name.split("/"))
            or re.search(r'[\\:*?"<>|]', name)
            or name.casefold() in seen
            or stat.S_ISLNK(info.external_attr >> 16)
            or not (name == "addon-modules.json" or name in CONFIG_FILES or any(
                name.startswith(directory + "/") for directory in PACKAGE_DIRECTORIES
            ))
        ):
            raise ValueError(f"Unexpected Blender profile ZIP member: {name}")
        seen.add(name.casefold())
        if name != "addon-modules.json":
            members.append(name)
    with archive.open("config/userpref.blend") as preferences:
        if preferences.read(12) != PROFILE_HEADER:
            raise ValueError("The bundle does not contain Blender 4.2 Windows preferences.")
    return members


def install_profile(profile: Path, bundle: Path) -> None:
    profile.parent.mkdir(parents=True, exist_ok=True)
    backup = profile.with_name(f"{profile.name}.before-transfer-{datetime.now():%Y%m%d-%H%M%S-%f}")
    with ZipFile(bundle) as archive, TemporaryDirectory(prefix="blender-profile-", dir=profile.parent) as temp:
        members = verify_bundle(archive)
        staged = Path(temp) / "profile"
        if profile.exists():
            shutil.copytree(profile, staged)
        archive.extractall(staged, members)
        if profile.exists():
            profile.rename(backup)
        try:
            staged.rename(profile)
        except OSError:
            if backup.exists():
                backup.rename(profile)
            raise
    print(f"Installed {len(members)} files into {profile}.")
    if backup.exists():
        print(f"Previous profile saved at {backup}.")


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("action", choices=("export", "install"))
    parser.add_argument("bundle", type=Path)
    parser.add_argument("--profile-dir", type=Path, help="Use an isolated Blender 4.2 profile for validation")
    parser.add_argument("--addon-list", type=Path, help="JSON array captured from the active profile before export")
    args = parser.parse_args()
    personal = (Path(os.environ["APPDATA"]) / "Blender Foundation/Blender/4.2").resolve()
    profile = (args.profile_dir or personal).resolve()
    if args.action == "export":
        if not args.addon_list:
            parser.error("--addon-list is required for export")
        export_profile(profile, args.bundle.resolve(), args.addon_list.resolve())
        return
    if profile == personal:
        processes = subprocess.check_output(("tasklist", "/FI", "IMAGENAME eq blender.exe", "/NH"))
        if b"blender.exe" in processes.lower():
            parser.error("Save your work and close Blender before installing into the personal profile.")
    install_profile(profile, args.bundle.resolve())


if __name__ == "__main__":
    main()
