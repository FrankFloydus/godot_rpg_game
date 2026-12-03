"""Check a concept PNG for multiple subjects and an optional opaque black background."""

from __future__ import annotations

import argparse
import json
from collections import deque
from pathlib import Path
from statistics import median


def foreground_components(image) -> list[tuple[int, tuple[int, int, int, int]]]:
    frame = image.convert("RGB")
    frame.thumbnail((224, 224))
    width, height = frame.size
    pixels = list(frame.getdata())
    border = (
        pixels[:width] + pixels[-width:]
        + pixels[0::width] + pixels[width - 1::width]
    )
    background = tuple(median(pixel[channel] for pixel in border) for channel in range(3))

    def difference(pixel):
        return max(abs(value - color) for value, color in zip(pixel, background))

    border_spread = sorted(difference(pixel) for pixel in border)
    cutoff = max(13, border_spread[int(len(border_spread) * 0.8)] * 2)
    if cutoff > 45:
        raise ValueError("the border is too varied for a reliable silhouette check")
    visible = bytearray(difference(pixel) >= cutoff for pixel in pixels)
    components = []
    min_pixels = int(width * height * 0.018)
    for start, hit in enumerate(visible):
        if not hit:
            continue
        visible[start] = 0
        component = deque([start])
        pixel_count = 0
        left = top = max(width, height)
        right = bottom = 0
        while component:
            index = component.popleft()
            row, col = divmod(index, width)
            pixel_count += 1
            left, right = min(col, left), max(col, right)
            top, bottom = min(row, top), max(row, bottom)
            for y, x in ((row - 1, col), (row + 1, col), (row, col - 1), (row, col + 1)):
                if 0 <= y < height and 0 <= x < width:
                    neighbor = y * width + x
                    if visible[neighbor]:
                        visible[neighbor] = 0
                        component.append(neighbor)
        if pixel_count >= min_pixels:
            components.append((pixel_count, (left, top, right, bottom)))
    return sorted(components, reverse=True)


def separated(first, second) -> bool:
    _, (left, top, right, bottom) = first
    _, (other_left, other_top, other_right, other_bottom) = second
    return (right + 3 < other_left or other_right + 3 < left
            or bottom + 3 < other_top or other_bottom + 3 < top)


def opaque_black_issues(image) -> list[str]:
    rgba = image.convert("RGBA")
    if rgba.getchannel("A").getextrema() != (255, 255):
        return ["the PNG contains transparent pixels"]
    rgb = rgba.convert("RGB")
    width, height = rgb.size
    border_strips = [(0, 0, width, 1), (0, height - 1, width, height),
                     (0, 0, 1, height), (width - 1, 0, width, height)]
    if any(rgb.crop(strip).getbbox() is not None for strip in border_strips):
        return ["the PNG border is not solid #000000"]
    return []


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("png", type=Path)
    parser.add_argument("--opaque-black", action="store_true",
                        help="Require a fully opaque canvas and a #000000 perimeter")
    args = parser.parse_args()
    try:
        from PIL import Image
        with Image.open(args.png) as picture:
            if picture.format != "PNG":
                raise ValueError("expected a PNG")
            if args.opaque_black:
                issues = opaque_black_issues(picture)
                if issues:
                    print(json.dumps({"result": "invalid_background", "issues": issues}))
                    return 1
            components = foreground_components(picture)
    except (ImportError, OSError, ValueError) as error:
        print(json.dumps({"result": "manual_check_required", "reason": str(error)}))
        return 2
    if not components:
        print(json.dumps({"result": "manual_check_required", "reason": "no reliable subject silhouette"}))
        return 2
    first, *others = components
    suspects = [
        second for second in others if second[0] >= first[0] * 0.22 and separated(first, second)
    ]
    if suspects:
        print(json.dumps({"result": "multiple_subjects_suspected", "comparable_components": 1 + len(suspects)}))
        return 1
    print(json.dumps({"result": "one_dominant_subject_detected", "visual_review_required": True}))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
