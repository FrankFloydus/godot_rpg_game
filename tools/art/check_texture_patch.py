"""Check whether an 8-bit PNG revision stays within its authorized pixel masks."""

from __future__ import annotations

import argparse
import json
from functools import reduce
from pathlib import Path

from PIL import Image, ImageChops


TEXTURE_MODES = {"L", "LA", "RGB", "RGBA"}
MASK_THRESHOLD = [0] + [255] * 255


def load_png(path: Path, modes: set[str]) -> Image.Image:
    with path.open("rb") as stream:
        header = stream.read(25)
        stream.seek(0)
        with Image.open(stream) as image:
            if image.format != "PNG" or header[24:25] != b"\x08":
                raise ValueError(f"{path} must be an 8-bit PNG")
            if image.mode not in modes:
                expected = ", ".join(sorted(modes))
                raise ValueError(f"{path} has mode {image.mode}. Expected {expected}")
            image.load()
            return image.copy()


def load_mask(path: Path, size: tuple[int, int]) -> Image.Image:
    mask = load_png(path, {"L"})
    if mask.size != size:
        raise ValueError(f"{path} measures {mask.size}, expected {size}")
    return mask.point(MASK_THRESHOLD)


def nonzero_pixels(image: Image.Image) -> int:
    return image.width * image.height - image.histogram()[0]


def mask_counts(paths: list[Path], delta: Image.Image) -> list[dict]:
    counts = []
    for path in paths:
        mask = load_mask(path, delta.size)
        changed = nonzero_pixels(ImageChops.multiply(delta, mask))
        counts.append({"path": str(path), "changed_pixels": changed})
    return counts


def check(args: argparse.Namespace) -> dict:
    before = load_png(args.before, TEXTURE_MODES)
    after = load_png(args.after, TEXTURE_MODES)
    if before.size != after.size or before.mode != after.mode:
        raise ValueError(
            f"{args.before} is {before.size} {before.mode} and "
            f"{args.after} is {after.size} {after.mode}. Expected matching size and mode"
        )

    # Union of differences across all channels, including a transparent pixel's color.
    channels = ImageChops.difference(before, after).split()
    delta = reduce(ImageChops.lighter, channels).point(MASK_THRESHOLD)
    allowed = load_mask(args.allowed, before.size)
    protected = mask_counts(args.protect, delta)
    required = mask_counts(args.require, delta)
    changed = nonzero_pixels(delta)
    outside = nonzero_pixels(ImageChops.subtract(delta, allowed))

    violations = []
    if not changed:
        violations.append("no_changes")
    if outside:
        violations.append("outside_allowed")
    if any(item["changed_pixels"] for item in protected):
        violations.append("protected_changes")
    if any(not item["changed_pixels"] for item in required):
        violations.append("required_missing_changes")
    return {
        "status": "fail" if violations else "pass",
        "mode": before.mode,
        "size": list(before.size),
        "changed_pixels": changed,
        "inside_allowed_pixels": changed - outside,
        "outside_allowed_pixels": outside,
        "protected": protected,
        "required": required,
        "violations": violations,
    }


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("before", type=Path, help="PNG before the revision")
    parser.add_argument("after", type=Path, help="PNG after the revision")
    parser.add_argument("--allowed", required=True, type=Path, help="8-bit L mask for permitted changes")
    parser.add_argument("--protect", action="append", default=[], type=Path, help="8-bit L mask for forbidden changes")
    parser.add_argument("--require", action="append", default=[], type=Path, help="8-bit L mask requiring some change")
    args = parser.parse_args()
    inputs = {
        "before": str(args.before),
        "after": str(args.after),
        "allowed": str(args.allowed),
        "protect": [str(path) for path in args.protect],
        "require": [str(path) for path in args.require],
    }
    try:
        report = check(args)
    except (OSError, ValueError, Image.DecompressionBombError) as error:
        print(json.dumps({"status": "error", "inputs": inputs, "error": str(error)}, sort_keys=True))
        return 2
    report["inputs"] = inputs
    print(json.dumps(report, sort_keys=True))
    return int(bool(report["violations"]))


if __name__ == "__main__":
    raise SystemExit(main())
