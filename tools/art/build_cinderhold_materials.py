
"""Build Cinderhold's aligned material maps with the RPG Diffuse Maps add-on."""
from __future__ import annotations

import argparse
import importlib.util
import json
from pathlib import Path
import re
import shutil
import tempfile

import numpy as np
from PIL import Image


ROOT = Path(__file__).resolve().parents[2]
HUB = ROOT / "game/scenes/locations/hub"
MATERIALS = HUB / "materials"
ADDON = ROOT / "dependencies/blender/rpg_diffuse_maps"


def load_addon_module(name):
    """Use the add-on's numerical modules without starting Blender's editor."""
    spec = importlib.util.spec_from_file_location(name, ADDON / f"{name}.py")
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


def load_rgb(path):
    with Image.open(path) as image:
        return np.asarray(image.convert("RGB"), dtype=np.float32) / 255.0


def compose_glass(rgb, pattern_path, lead_cutoff):
    with Image.open(pattern_path) as image:
        layout = np.asarray(image.convert("RGB").resize((rgb.shape[1], rgb.shape[0]), Image.Resampling.BILINEAR))
    mask = layout.max(axis=2) <= lead_cutoff
    gray = rgb @ np.array((0.2126, 0.7152, 0.0722), dtype=np.float32)
    panes = layout.astype(np.float32) / 255.0
    panes *= (1.0 + 1.15 * (gray - np.median(gray)))[..., None]
    panes[mask] = (0.17, 0.175, 0.18)
    return np.clip(panes, 0.0, 1.0), mask


def texture_path(folder, name, role):
    return folder / role / f"{name}_{role}.png"


def publish_files(staged, targets, backup_dir):
    """Keep earlier files recoverable until the whole material is published."""
    backups = {}
    installed = []
    try:
        for role, target in targets.items():
            target.parent.mkdir(parents=True, exist_ok=True)
            if target.exists():
                backup = backup_dir / target.name
                shutil.copyfile(target, backup)
                backups[target] = backup
            staged[role].replace(target)
            installed.append(target)
    except OSError:
        for target in reversed(installed):
            if target in backups:
                backups[target].replace(target)
            else:
                target.unlink(missing_ok=True)
        raise


def export_texture_set(name, source_path, settings, addon_math, addon_metal, addon_io):
    if not re.fullmatch(r"[a-z0-9_]+", name):
        raise ValueError(f"{name}: expected an underscore-separated material ID")
    rgb = load_rgb(source_path)
    pattern = settings.get("leaded_pattern")
    mask = None
    if pattern:
        rgb, mask = compose_glass(rgb, HUB / pattern, settings["lead_cutoff"])

    # Match the add-on's Blender bottom-up image convention, including +Y normals.
    bottom_up = np.ascontiguousarray(rgb[::-1])
    maps = addon_math.generate_maps(
        bottom_up,
        roles=("normal", "ao"),
        normal_strength=settings["normal_strength"],
        normal_fine=settings.get("normal_fine", 0.35),
        normal_medium=settings.get("normal_medium", 0.85),
        normal_broad=settings.get("normal_broad", 0.18),
        detail_scale=0.85,
        ao_strength=settings.get("ao_strength", 0.32),
        ao_floor=0.66,
        wrap=settings["repeat"],
    )
    tilt = np.maximum(0.0, 1.0 - (maps["normal"][..., 2] * 2.0 - 1.0))
    scale = max(float(np.quantile(tilt, 0.98)), np.finfo(np.float32).eps)
    relief = np.minimum(np.sqrt(tilt / scale), 1.0)
    roughness_rgb = np.repeat(relief[..., None], 3, axis=2)
    maps["roughness"] = addon_math.generate_maps(
        roughness_rgb,
        roles="roughness",
        roughness_source="LUMINANCE",
        roughness_base=settings["roughness"],
        roughness_variation=settings.get("roughness_variation", 0.20),
        roughness_radius=3,
        roughness_blur=1.5,
        wrap=settings["repeat"],
    )["roughness"]
    if settings.get("center_roughness"):
        roughness = maps["roughness"]
        maps["roughness"] = np.clip(roughness + settings["roughness"] - roughness.mean(), 0.0, 1.0)

    if pattern:
        maps["metallic"] = addon_metal.generate_metallic(
            bottom_up, mode="MASK", mask=np.ascontiguousarray(mask[::-1], dtype=np.float32)
        )
        if sorted(np.unique(maps["metallic"]).tolist()) != [0.0, 1.0]:
            raise ValueError(f"{name}: the metal mask must contain opaque lead and dielectric panes")
        print(f"{name}: lead covers {float(mask.mean()):.1%} of the authored pattern")
    else:
        metallic = addon_metal.generate_metallic(
            bottom_up, mode="CONSTANT", value=settings["metallic"]
        )
        maps["metallic"] = np.full(bottom_up.shape[:2], metallic, dtype=np.float32)
    for role, data in maps.items():
        if not np.isfinite(data).all() or float(data.min()) < 0 or float(data.max()) > 1:
            raise ValueError(f"{name}: invalid {role} data")
    scale = settings.get("uv_scale", [1.0, 1.0, 1.0])
    if len(scale) != 3:
        raise ValueError(f"{name}: uv_scale must have three components")
    uv_scale = ", ".join(str(part) for part in scale)
    folder = MATERIALS / name
    targets = {role: texture_path(folder, name, role) for role in ("diffuse", *maps)}
    resource_path = folder / f"{name}.tres"
    referenced_roles = ("diffuse", "normal", "roughness", "ao", *(("metallic",) if pattern else ()))
    texture_paths = {role: "res://" + targets[role].relative_to(ROOT / "game").as_posix()
                     for role in referenced_roles}
    existing_uid = ""
    if resource_path.is_file():
        with resource_path.open(encoding="utf-8") as file:
            match = re.search(r' uid="uid://[^"]+"', file.readline())
        if match:
            existing_uid = match[0]
    resource = [
        f'[gd_resource type="StandardMaterial3D" load_steps={len(texture_paths) + 1} format=3{existing_uid}]',
        "",
        *[f'[ext_resource type="Texture2D" path="{path}" id="{key}"]' for key, path in texture_paths.items()],
        "",
        "[resource]",
        f'resource_name = "{name.replace("_", " ").title()}"',
        'albedo_texture = ExtResource("diffuse")',
        "roughness = 1.0",
        'roughness_texture = ExtResource("roughness")',
        f'metallic = {1.0 if pattern else settings["metallic"]}',
        f'metallic_specular = {settings.get("specular", 0.42)}',
        "normal_enabled = true",
        'normal_texture = ExtResource("normal")',
        "ao_enabled = true",
        'ao_texture = ExtResource("ao")',
        "texture_filter = 5",
        f"texture_repeat = {str(settings['repeat']).lower()}",
        f"uv1_scale = Vector3({uv_scale})",
    ]
    if pattern:
        resource.append('metallic_texture = ExtResource("metallic")')
    if settings.get("emission"):
        resource.extend((
            "emission_enabled = true",
            "emission = Color(1, 1, 1, 1)",
            "emission_operator = 1",
            f"emission_energy_multiplier = {settings['emission']}",
            'emission_texture = ExtResource("diffuse")',
        ))
    if settings.get("two_sided"):
        resource.append("cull_mode = 2")
    if settings.get("triplanar"):
        resource.append("uv1_triplanar = true")
        resource.append("uv1_world_triplanar = true")
    if settings.get("tint"):
        resource.append(f"albedo_color = Color({', '.join(map(str, settings['tint']))})")
    folder.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(prefix=".build-", dir=folder) as temp:
        stage = Path(temp)
        staged = addon_io.publish_maps(stage, name, maps)
        staged["diffuse"] = stage / f"{name}_diffuse.png"
        if not pattern and source_path.suffix.lower() == ".png":
            shutil.copyfile(source_path, staged["diffuse"])
        else:
            Image.fromarray(np.rint(rgb * 255).astype(np.uint8)).save(staged["diffuse"])
        staged["resource"] = stage / resource_path.name
        staged["resource"].write_text("\n".join(resource) + "\n", encoding="utf-8")
        backup_dir = stage / "backup"
        backup_dir.mkdir()
        publish_files(staged, {**targets, "resource": resource_path}, backup_dir)
    print(f"{name}: {source_path.name}, {rgb.shape[1]}×{rgb.shape[0]} diffuse / normal / roughness / AO / metallic")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--material", action="append", help="Only update these material IDs")
    options = parser.parse_args()
    with (MATERIALS / "recipes.json").open(encoding="utf-8") as file:
        recipes = json.load(file)
    selected = options.material or recipes
    addon_math = load_addon_module("map_math")
    addon_metal = load_addon_module("metallic_map")
    addon_io = load_addon_module("map_io")
    for name in selected:
        if name not in recipes:
            parser.error(f"unknown material: {name}")
        settings = recipes[name]
        if settings["metallic"] not in (0.0, 1.0):
            raise ValueError(f"{name}: metallic must be binary, or use an authored mask")
        source_path = HUB / settings["source"]
        if not source_path.is_file():
            parser.error(f"{name}: missing diffuse {source_path.relative_to(HUB)}")
        export_texture_set(name, source_path, settings, addon_math, addon_metal, addon_io)


if __name__ == "__main__":
    main()
