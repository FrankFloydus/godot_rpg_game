"""Asset-relative paths and linear PNG export for Blender's bottom-up map arrays."""

import errno
import os
from pathlib import Path, PureWindowsPath
import re
import shutil
import struct
import tempfile
import zlib

import numpy as np


MAP_CHANNELS = {"normal": 3, "roughness": 1, "ao": 1, "height": 1, "metallic": 1, "orm": 3}
DIFFUSE_SUFFIX = re.compile(r"[\s_.-]*(?:diffuse|albedo|base[\s_.-]*colou?r)(?:[\s_.-]*\d+k)?$", re.IGNORECASE)
GENERIC_IMAGE_NAMES = {"", "color", "colour", "diff", "image", "texture", "texture_0", "textures", "tex"}


def output_folder(blend_filepath, relative_folder):
    """Resolve a folder inside the asset containing the saved Blender file."""
    blend = Path(blend_filepath)
    if not blend.is_absolute() or blend.suffix.lower() != ".blend" or not blend.is_file():
        raise ValueError("Save the Blender file before exporting maps")

    relative = PureWindowsPath(str(relative_folder).strip() or "textures")
    if relative.drive or relative.root or ".." in relative.parts:
        raise ValueError("Use an asset-relative folder, such as textures")
    if any(part.endswith((".", " ")) or re.search(r'[<>:"|?*\x00-\x1f]', part) for part in relative.parts):
        raise ValueError("The output folder contains an invalid folder name")

    root = blend.parent.resolve()
    folder = root.joinpath(*relative.parts).resolve()
    if not folder.is_relative_to(root):
        raise ValueError("The output folder resolves outside this asset")
    return folder


def _safe_stem(name):
    stem = re.sub(r"[^\w.-]+", "_", name).strip(" ._-")
    if stem and PureWindowsPath(stem).is_reserved():
        stem = f"asset_{stem}"
    return stem


def filename_prefix(image_filepath, blend_filepath, material_name, *, multiple_materials=False, override=""):
    """Choose a portable base name for all the maps in an export."""
    if override.strip():
        explicit = _safe_stem(override)
        if not explicit:
            raise ValueError("Enter a map name with at least one letter or number")
        return explicit

    # Blender uses // for file paths relative to the .blend, even without a directory.
    source = PureWindowsPath(str(image_filepath).removeprefix("//")).stem
    prefix = _safe_stem(DIFFUSE_SUFFIX.sub("", source))
    if prefix.casefold() in GENERIC_IMAGE_NAMES:
        prefix = _safe_stem(PureWindowsPath(blend_filepath).stem) or "asset"
    if multiple_materials:
        material = _safe_stem(material_name)
        uses_material = prefix.casefold() == material.casefold() or prefix.casefold().endswith(f"_{material.casefold()}")
        if material and not uses_material:
            prefix = f"{prefix}_{material}"
    return prefix


def _map_array(values, channels):
    array = np.asarray(values, dtype=np.float32)
    if channels == 1:
        valid_shape = array.ndim == 2 and all(array.shape)
    else:
        valid_shape = array.ndim == 3 and array.shape[2] == channels and all(array.shape[:2])
    if not valid_shape or not np.isfinite(array).all():
        raise ValueError("Map data must be finite and have the expected image dimensions and channels")
    return array


def pack_orm(ao, roughness, metallic):
    """Pack occlusion, roughness and metallic into linear R, G and B."""
    ao = _map_array(ao, 1)
    roughness = _map_array(roughness, 1)
    metallic = np.asarray(metallic, dtype=np.float32)
    if ao.shape != roughness.shape or (metallic.ndim and metallic.shape != ao.shape):
        raise ValueError("All ORM channels must use the same image dimensions")
    if not np.isfinite(metallic).all():
        raise ValueError("Metallic values must be finite")
    packed = np.empty((*ao.shape, 3), dtype=np.float32)
    for channel, values in enumerate((ao, roughness, metallic)):
        packed[..., channel] = np.clip(values, 0.0, 1.0)
    return packed


def _write_chunk(stream, chunk_type, data):
    stream.write(struct.pack(">I", len(data)))
    stream.write(chunk_type)
    stream.write(data)
    stream.write(struct.pack(">I", zlib.crc32(data, zlib.crc32(chunk_type))))


def _write_png(path, values, channels):
    """Encode 8-bit data samples without an sRGB or gamma conversion."""
    height, width = values.shape[:2]
    color_type = 0 if channels == 1 else 2
    compress = zlib.compressobj()
    with path.open("xb") as stream:
        stream.write(b"\x89PNG\r\n\x1a\n")
        _write_chunk(stream, b"IHDR", struct.pack(">IIBBBBB", width, height, 8, color_type, 0, 0, 0))
        for row in values[::-1]:
            pixels = np.rint(np.clip(row, 0.0, 1.0) * 255).astype(np.uint8).ravel()
            # PNG Sub leaves the first pixel intact and offsets the others by their left neighbor.
            filtered = pixels.copy()
            filtered[channels:] -= pixels[:-channels]
            data = compress.compress(b"\x01" + filtered.tobytes())
            if data:
                _write_chunk(stream, b"IDAT", data)
        _write_chunk(stream, b"IDAT", compress.flush())
        _write_chunk(stream, b"IEND", b"")


def _check_destination(target, replace):
    if target.is_symlink() or (target.exists() and not target.is_file()):
        raise ValueError(f"Map destination is not a regular file: {target.name}")
    if not replace and target.exists():
        raise FileExistsError(errno.EEXIST, "Map already exists. Enable Replace Existing to overwrite it", target)


def _install_new(staged, target):
    if os.name == "nt":
        # Windows rename is atomic on the same volume and fails if target exists.
        os.rename(staged, target)
    else:
        # POSIX rename can replace a target. A hard link publishes without clobbering.
        os.link(staged, target)


def publish_maps(folder, prefix, maps, *, replace=False):
    """Stage an export before publishing and roll back an interrupted write."""
    if not prefix or _safe_stem(prefix) != prefix:
        raise ValueError("Map filename prefix must be a portable basename")
    if not maps or maps.keys() - MAP_CHANNELS.keys():
        raise ValueError("Choose at least one supported map to export")
    arrays = {role: _map_array(values, MAP_CHANNELS[role]) for role, values in maps.items()}
    if len({array.shape[:2] for array in arrays.values()}) != 1:
        raise ValueError("All exported maps must use the same image dimensions")

    folder = Path(folder)
    folder.mkdir(parents=True, exist_ok=True)
    targets = {role: folder / f"{prefix}_{role}.png" for role in arrays}
    for target in targets.values():
        _check_destination(target, replace)

    stage = Path(tempfile.mkdtemp(prefix=".rpg-maps-", dir=folder))
    backups = {}
    published = []
    try:
        for role, array in arrays.items():
            _write_png(stage / targets[role].name, array, MAP_CHANNELS[role])
        for target in targets.values():
            _check_destination(target, replace)
            if replace and target.exists():
                backup = stage / f"{target.name}.backup"
                os.replace(target, backup)
                backups[target] = backup
            _install_new(stage / target.name, target)
            published.append(target)
    except BaseException:
        rollback_errors = []
        for target in reversed(published):
            if target in backups:
                continue
            try:
                target.unlink(missing_ok=True)
            except OSError as error:
                rollback_errors.append(error)
        for target, backup in backups.items():
            try:
                os.replace(backup, target)
            except OSError as error:
                rollback_errors.append(error)
        if rollback_errors:
            raise OSError(f"Could not roll back the export. Backup files remain in {stage}") from rollback_errors[0]
        shutil.rmtree(stage, ignore_errors=True)
        raise

    shutil.rmtree(stage, ignore_errors=True)
    return targets
