"""Build the local ImageGen reference boards from the indexed Skyrim diffuse set."""

import csv
import re
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont, ImageOps


ROOT = Path(__file__).resolve().parents[2]
CATALOG = ROOT / "docs/art/references"
OUTPUT = ROOT / "texture_style_references/skyrim/png/studies/equipment"


def texture_paths():
    with (CATALOG / "skyrim-textures.csv").open(encoding="utf-8", newline="") as stream:
        return {row["member"]: ROOT / row["output"] for row in csv.DictReader(stream)}


def load_entries(paths):
    index = (CATALOG / "skyrim-equipment-index.md").read_text(encoding="utf-8")
    pattern = r"^\| (\d\d) \| (Armor|Shield|Weapon) \| `[^\n]*?\.bsa` \| `(textures/[^\n]+?\.dds)` \|"
    entries = [
        (number, category, Path(member), paths[member])
        for number, category, member in re.findall(pattern, index, flags=re.MULTILINE)
    ]
    listed = {path for _, _, _, path in entries}
    if len(entries) != 56 or len(listed) != 56 or not all(path.is_file() for path in listed):
        raise ValueError("Restore the 56 indexed PNGs before building the boards.")
    return entries


def write_board(page, entries):
    columns, rows = 7, 4
    cell_width, cell_height, header = 328, 291, 80
    canvas = Image.new("RGB", (columns * cell_width, header + rows * cell_height), "#27282a")
    draw = ImageDraw.Draw(canvas)
    large = ImageFont.truetype("segoeui.ttf", 33)
    small = ImageFont.truetype("segoeui.ttf", 17)
    start = (page - 1) * 28
    draw.text((22, 12), f"Skyrim vanilla equipment diffuse atlases | {page}/2", font=large, fill="#ecedf0")
    draw.text((23, 55), f"Source plates {start + 1:02d}-{start + 28:02d} of 56", font=small, fill="#a9abb0")
    for pos, (number, category, member, source) in enumerate(entries):
        x = pos % columns * cell_width
        y = pos // columns * cell_height + header
        draw.rectangle((x + 5, y + 4, x + cell_width - 5, y + cell_height - 4), fill="#303134")
        with Image.open(source) as source_image:
            thumb = ImageOps.contain(source_image.convert("RGBA"), (310, 237), Image.Resampling.LANCZOS)
        canvas.paste(thumb, (x + (cell_width - thumb.width) // 2, y + 8 + (237 - thumb.height) // 2), thumb)
        draw.text((x + 12, y + 249), f"{number}  {member.stem}", font=small, fill="#ecedf0")
        draw.text((x + 12, y + 272), f"{category} / {member.parts[2]}", font=small, fill="#afb1b6")
    canvas.save(OUTPUT / f"board_{page:02d}.png", optimize=True)


def write_samples(paths):
    samples = (
        ("textures/armor/draugr/maledraugrarmor.dds", (350, 110, 885, 350), "iron_plate_detail.png"),
        ("textures/armor/draugr/maledraugrgauntlets.dds", (486, 295, 635, 430), "iron_rivet_detail.png"),
        ("textures/armor/steel/m/steelarmor.dds", (665, 1500, 830, 1830), "steel_quiet_face.png"),
        ("textures/armor/dwarven/m/dwarvenarmor.dds", (139, 1249, 307, 1417), "bronze_quiet_face.png"),
    )
    for member, box, name in samples:
        with Image.open(paths[member]) as atlas:
            if box[2] > atlas.width or box[3] > atlas.height:
                raise ValueError(f"Reference crop exceeds the bounds of {member}.")
            crop = atlas.convert("RGBA").crop(box)
        background = Image.new("RGBA", crop.size, (48, 48, 48, 255))
        Image.alpha_composite(background, crop).convert("RGB").save(OUTPUT / name, optimize=True)


def main():
    paths = texture_paths()
    entries = load_entries(paths)
    OUTPUT.mkdir(parents=True, exist_ok=True)
    for page in (1, 2):
        start = (page - 1) * 28
        write_board(page, entries[start:start + 28])
    write_samples(paths)
    print(f"Wrote two 28-reference boards and material detail samples to {OUTPUT}")


if __name__ == "__main__":
    main()
