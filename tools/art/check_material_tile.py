"""Measure PNG tile wraps and optionally make a 3 × 3 comparison preview."""

from __future__ import annotations

import argparse
import json
from pathlib import Path

from PIL import Image, ImageChops, ImageDraw, ImageStat


def load_tile(path: Path) -> Image.Image:
    with Image.open(path) as image:
        if image.format != "PNG" or image.is_animated:
            raise ValueError(f"Expected a still PNG at {path}")
        if image.mode.startswith("I;16"):
            # Pillow's direct conversion clips 16-bit grayscale values above 255.
            return image.convert("I").point(lambda value: value / 257 + 0.5).convert("RGB")
        return image.convert("RGB")


def rgb_delta(first: Image.Image, second: Image.Image) -> float:
    return sum(ImageStat.Stat(ImageChops.difference(first, second)).mean) / 3


def luma(image: Image.Image) -> float:
    red, green, blue = ImageStat.Stat(image).mean
    return 0.2126 * red + 0.7152 * green + 0.0722 * blue


def axis_stats(image: Image.Image, band_count: int) -> dict:
    """Measure across columns. A transposed image measures the same quantities across rows."""
    width, height = image.size
    wrap = rgb_delta(image.crop((width - 1, 0, width, height)), image.crop((0, 0, 1, height)))
    adjacent = rgb_delta(image.crop((0, 0, width - 1, height)), image.crop((1, 0, width, height)))
    bands = min(band_count, width)
    return {
        "wrap_rgb_delta": round(wrap, 4),
        "adjacent_rgb_delta": round(adjacent, 4),
        "wrap_to_adjacent": round(wrap / adjacent, 4) if adjacent else None,
        "band_luma": [
            round(luma(image.crop((width * index // bands, 0, width * (index + 1) // bands, height))), 4)
            for index in range(bands)
        ],
    }


def describe(path: Path, source: Image.Image, size: tuple[int, int], bands: int) -> dict:
    tile = source.resize(size, Image.Resampling.LANCZOS) if source.size != size else source
    return {
        "path": str(path),
        "source_size": list(source.size),
        "luma": round(luma(tile), 4),
        "x": axis_stats(tile, bands),
        "y": axis_stats(tile.transpose(Image.Transpose.TRANSPOSE), bands),
    }


def write_preview(path: Path, sources: dict[str, Image.Image], size: tuple[int, int], tile_size: int) -> None:
    scale = min(1.0, tile_size / max(size))
    width, height = (max(1, round(dimension * scale)) for dimension in size)
    repeat_width, repeat_height = 3 * width, 3 * height
    gap, header = 12, 24
    canvas = Image.new("RGB", (len(sources) * (repeat_width + gap) - gap, repeat_height + header), (26, 26, 26))
    draw = ImageDraw.Draw(canvas)
    for index, (label, source) in enumerate(sources.items()):
        offset = index * (repeat_width + gap)
        draw.text((offset + 2, 5), label.title(), fill="white")
        tile = source.resize((width, height), Image.Resampling.LANCZOS)
        for row in range(3):
            for column in range(3):
                canvas.paste(tile, (offset + column * width, header + row * height))
    canvas.save(path, format="PNG")


def check(args: argparse.Namespace) -> dict:
    paths = {"candidate": args.candidate}
    if args.reference is not None:
        paths["reference"] = args.reference
    sources = {label: load_tile(path) for label, path in paths.items()}
    common_size = (min(source.width for source in sources.values()), min(source.height for source in sources.values()))
    size = tuple(args.analysis_size) if args.analysis_size else common_size
    if min(size) < 2:
        raise ValueError("Analysis needs at least two pixels along each axis")
    if args.bands < 1 or args.preview_tile_size < 1:
        raise ValueError("Band count and preview tile size must be positive")

    report = {
        "analysis_size": list(size),
        "metric": "Mean absolute RGB differences in 8-bit code values, with alpha ignored",
        "luma_metric": "Rec. 709 weighted RGB code values, with alpha ignored",
        "x_axis": "Left to right, with column bands",
        "y_axis": "Top to bottom, with row bands",
        **{label: describe(path, sources[label], size, args.bands) for label, path in paths.items()},
    }
    if args.preview:
        if any(args.preview.resolve() == source.resolve() for source in paths.values()):
            raise ValueError("The preview path must be distinct from the source images")
        write_preview(args.preview, sources, size, args.preview_tile_size)
        report["preview"] = str(args.preview)
    return report


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("candidate", type=Path, help="Generated tile PNG")
    parser.add_argument("--reference", type=Path, help="Optional native comparison PNG")
    parser.add_argument("--analysis-size", type=int, nargs=2, metavar=("WIDTH", "HEIGHT"),
                        help="Matched analysis dimensions, defaulting to the shared dimensions without upsampling")
    parser.add_argument("--bands", type=int, default=8, help="Number of luma bands per axis (default 8)")
    parser.add_argument("--preview", type=Path, help="Write the optional 3 × 3 PNG preview to this path")
    parser.add_argument("--preview-tile-size", type=int, default=256,
                        help="Longest side of each preview tile in pixels (default 256)")
    args = parser.parse_args()
    try:
        report = check(args)
    except (OSError, ValueError, Image.DecompressionBombError) as error:
        print(json.dumps({"error": str(error)}, ensure_ascii=False))
        return 2
    print(json.dumps(report, ensure_ascii=False, indent=2))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
