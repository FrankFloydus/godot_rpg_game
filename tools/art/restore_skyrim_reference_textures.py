"""Restore local Skyrim Special Edition texture references directly to PNG."""

from __future__ import annotations

import argparse
import csv
import hashlib
import io
import os
import struct
import sys
import tempfile
from collections import Counter
from contextlib import ExitStack
from pathlib import Path, PurePosixPath


REPO_ROOT = Path(__file__).resolve().parents[2]
MEDIA_DIR = PurePosixPath("texture_style_references/skyrim/png")
DEFAULT_MANIFEST = REPO_ROOT / "docs/art/references/skyrim-textures.csv"
REQUIRED_COLUMNS = {
    "output", "archive", "member", "width", "height", "mode", "dds_sha256",
    "pixel_sha256", "png_sha256", "usage",
}


def sha256(data: bytes) -> str:
    return hashlib.sha256(data).hexdigest()


def rgba_hash(image) -> str:
    return sha256(image.convert("RGBA").tobytes())


def read_manifest(path: Path) -> list[dict[str, str]]:
    with path.open(encoding="utf-8-sig", newline="") as stream:
        table = csv.DictReader(stream)
        missing = REQUIRED_COLUMNS - set(table.fieldnames or [])
        if missing:
            raise ValueError(f"{path} is missing columns {', '.join(sorted(missing))}")
        rows = list(table)
    if not rows:
        raise ValueError(f"{path} contains no reference entries")
    seen_outputs = set()
    for line, row in enumerate(rows, 2):
        if any(row.get(column) is None for column in REQUIRED_COLUMNS):
            raise ValueError(f"{path} line {line} is incomplete")
        output = PurePosixPath(row["output"])
        archive = PurePosixPath(row["archive"])
        member = PurePosixPath(row["member"])
        if (
            not output.is_relative_to(MEDIA_DIR)
            or output.suffix.lower() != ".png"
            or len(archive.parts) != 1
            or archive.suffix.lower() != ".bsa"
            or not member.is_relative_to("textures")
            or member.suffix.lower() != ".dds"
            or any(".." in value.parts or "\\" in str(value) or ":" in str(value)
                   for value in (output, archive, member))
        ):
            raise ValueError(f"{path} line {line} has an invalid PNG, BSA, or DDS path")
        if min(int(row["width"]), int(row["height"])) < 1:
            raise ValueError(f"{path} line {line} has invalid image dimensions")
        key = str(output).casefold()
        if key in seen_outputs:
            raise ValueError(f"{path} line {line} repeats output {output}")
        seen_outputs.add(key)
    return rows


def read_bsa_index(stream) -> tuple[int, dict[str, tuple[int, int]]]:
    header = stream.read(36)
    magic, version, table_offset, flags, folder_count, file_count, _, name_bytes, _ = (
        struct.unpack("<4s8I", header)
    )
    if magic != b"BSA\0" or version != 105 or flags & 3 != 3:
        raise ValueError("expected a Skyrim Special Edition v105 BSA with member names")
    stream.seek(table_offset)
    folder_records = list(struct.iter_unpack("<QIIQ", stream.read(24 * folder_count)))
    records = []
    for _, count, _, _ in folder_records:
        length = stream.read(1)[0]
        folder = stream.read(length).rstrip(b"\0").decode("utf-8")
        for _, size, offset in struct.iter_unpack("<QII", stream.read(16 * count)):
            records.append((folder, size, offset))
    names = stream.read(name_bytes).rstrip(b"\0").decode("utf-8").split("\0")
    if len(records) != file_count or len(names) != file_count:
        raise ValueError("BSA member table is incomplete")
    return flags, {
        f"{folder}/{name}".replace("\\", "/").casefold(): (size, offset)
        for (folder, size, offset), name in zip(records, names)
    }


def read_dds(stream, size: int, offset: int, flags: int, decompress) -> bytes:
    stream.seek(offset)
    stored_size = size & 0x3FFFFFFF
    payload = stream.read(stored_size)
    if len(payload) != stored_size:
        raise ValueError("BSA member data is incomplete")
    if flags & 0x100:
        payload = payload[1 + payload[0]:]
    if bool(flags & 4) ^ bool(size & 0x40000000):
        expected_size = struct.unpack_from("<I", payload)[0]
        payload = decompress(payload[4:])
        if len(payload) != expected_size:
            raise ValueError("BSA decompressed size does not match the member record")
    if not payload.startswith(b"DDS "):
        raise ValueError("archive member is not a DDS")
    return payload


def verify_image(image, row: dict[str, str]) -> str:
    expected_size = (int(row["width"]), int(row["height"]))
    if image.size != expected_size or (row["mode"] and image.mode != row["mode"]):
        raise ValueError(f"expected {expected_size} {row['mode']}, got {image.size} {image.mode}")
    pixels = rgba_hash(image)
    if row["pixel_sha256"] and pixels != row["pixel_sha256"].lower():
        raise ValueError("normalized RGBA pixels differ from the manifest")
    return pixels


def existing_png(path: Path, row: dict[str, str], image_api) -> tuple[str, bool]:
    try:
        with image_api.open(path) as image:
            if image.format != "PNG":
                raise ValueError("existing file is not a PNG")
            pixels = verify_image(image, row)
        known = bool(row["pixel_sha256"]) or (
            bool(row["png_sha256"]) and sha256(path.read_bytes()) == row["png_sha256"].lower()
        )
        return pixels, known
    except (OSError, ValueError) as error:
        raise ValueError(
            f"{path} differs from the reference ({error}). Keep it and restore to a new "
            "directory with --output-root."
        ) from error


def publish_png(image, target: Path) -> None:
    target.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.NamedTemporaryFile(dir=target.parent, suffix=".png", delete=False) as stream:
        staged = Path(stream.name)
        try:
            image.save(stream, format="PNG", compress_level=4)
        except BaseException:
            stream.close()
            staged.unlink(missing_ok=True)
            raise
    try:
        os.link(staged, target)
    finally:
        staged.unlink(missing_ok=True)


def restore(data_dir: Path, output_root: Path, rows, image_api, decompress) -> Counter:
    media_root = output_root.joinpath(*MEDIA_DIR.parts)
    if media_root.resolve() != media_root:
        raise ValueError(f"{media_root} resolves outside the expected reference path")
    results = Counter()
    with ExitStack() as stack:
        archives = {}
        for row in rows:
            member = row["member"].casefold()
            target = output_root.joinpath(*PurePosixPath(row["output"]).parts)
            if not target.resolve().is_relative_to(media_root):
                raise ValueError(f"{target} resolves outside the reference directory")
            existing_pixels = None
            if target.exists():
                existing_pixels, verified = existing_png(target, row, image_api)
                if verified:
                    results["existing"] += 1
                    continue
            archive = row["archive"]
            try:
                if archive not in archives:
                    stream = stack.enter_context((data_dir / archive).open("rb"))
                    archives[archive] = (stream, *read_bsa_index(stream))
                stream, flags, members = archives[archive]
                if member not in members:
                    raise ValueError("member was not found")
                size, offset = members[member]
                raw = read_dds(stream, size, offset, flags, decompress)
                if row["dds_sha256"] and sha256(raw) != row["dds_sha256"].lower():
                    raise ValueError("source DDS hash differs from the manifest")
                with image_api.open(io.BytesIO(raw)) as image:
                    decoded = image if not row["mode"] or image.mode == row["mode"] else image.convert(row["mode"])
                    decoded_pixels = verify_image(decoded, row)
                    if existing_pixels is not None:
                        if existing_pixels != decoded_pixels:
                            raise ValueError(
                                f"{target} differs from the original pixels. Keep it and restore "
                                "to a new directory with --output-root."
                            )
                        results["existing"] += 1
                    else:
                        try:
                            publish_png(decoded, target)
                            results["restored"] += 1
                        except FileExistsError:
                            raced_pixels, _ = existing_png(target, row, image_api)
                            if raced_pixels != decoded_pixels:
                                raise
                            results["existing"] += 1
            except (OSError, ValueError, RuntimeError, struct.error, IndexError) as error:
                raise ValueError(f"{archive} / {member} - {error}") from error
    return results


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--data-dir", type=Path, required=True, help="Skyrim Special Edition Data folder")
    parser.add_argument("--manifest", type=Path, default=DEFAULT_MANIFEST, help="reference CSV")
    parser.add_argument("--output-root", type=Path, default=REPO_ROOT, help="root for repo-relative PNG paths")
    args = parser.parse_args()
    try:
        from lz4.frame import decompress
        from PIL import Image
    except ImportError:
        print("Install the required Python packages with python -m pip install Pillow lz4", file=sys.stderr)
        return 2
    try:
        results = restore(
            args.data_dir.resolve(), args.output_root.resolve(), read_manifest(args.manifest),
            Image, decompress,
        )
    except (OSError, ValueError) as error:
        print(error, file=sys.stderr)
        return 1
    print(f"Restored {results['restored']} PNG files. Verified {results['existing']} existing PNG files.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
