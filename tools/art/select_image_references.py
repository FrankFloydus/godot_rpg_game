"""Select a small ordered set of local image references for a project art brief."""

from __future__ import annotations

import argparse
import csv
import importlib.util
import json
import re
import sys
from pathlib import Path


ROOT = Path(__file__).resolve().parents[2]
CATALOG = ROOT / "docs/art/references"


def words(value: str) -> set[str]:
    return set(re.findall(r"[a-z0-9]+", value.casefold()))


def add_reference(references: list[dict[str, str]], raw_path: str, role: str, guidance: str) -> None:
    path = (ROOT / raw_path).resolve()
    if path.is_file() and all(item["path"] != path.as_posix() for item in references):
        references.append({"path": path.as_posix(), "role": role, "guidance": guidance})


def environment_shape(name: str, subject: str) -> str | None:
    shapes = json.loads((CATALOG / "skyrim-mesh-views.json").read_text(encoding="utf-8"))
    key = name.casefold().replace(" ", "_")
    candidates = [row for row in shapes if row["usage"] == "environment_shape"
                  and row["category"] in {key, f"{key}s", f"{key}es"} and (ROOT / row["output"]).is_file()]
    keywords = words(subject)
    match = min(candidates, key=lambda row: (
        -len(keywords & words(row.get("subject", "") + " " + Path(row["output"]).stem)), row["output"],
    ), default=None)
    return match["output"] if match else None


def select_typed(kind: str, subject: str, materials: list[str], view: str, context: str):
    module_path = ROOT / "dependencies/blender/ai_pipeline_workflow/project_context.py"
    spec = importlib.util.spec_from_file_location("rpg_image_project_context", module_path)
    if spec is None or spec.loader is None:
        raise ImportError(f"Cannot load the project reference resolver at {module_path}")
    module = importlib.util.module_from_spec(spec)
    sys.modules[spec.name] = module
    spec.loader.exec_module(module)
    return module.resolve_visual_inputs(
        ROOT, kind=kind, subject=subject, material=", ".join(materials), view=view, brief=context,
    )


def typed_reference_role(path: Path, guidance: str) -> str:
    parts = path.relative_to(ROOT).parts
    if "equipment_fit" in parts:
        return "fit"
    if "equipment_mesh_views" in parts or "shapes" in parts:
        return "shape"
    if "creatures" in parts and parts[0] == "texture_style_references":
        return "creature_diffuse" if "diffuse" in parts else "anatomy"
    approved = re.match(r"Approved project (\S+) finish", guidance)
    if approved:
        return f"approved_{approved[1]}"
    material = re.match(r"(?:Native|Original) (\w+) ", guidance)
    return f"diffuse_{material[1]}" if material else "material"


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--kind", required=True, choices=("equipment", "prop", "environment", "creature", "texture"))
    parser.add_argument("--material", action="append", default=[], help="Dominant material. Repeat once for a second visible material.")
    parser.add_argument("--shape", help="Environment shape folder, such as arches or doors.")
    parser.add_argument("--family", help="Creature family folder, such as undead or arthropod.")
    parser.add_argument("--race", help="Project race, such as boneworn for its native equipment fit.")
    parser.add_argument("--subject", default="", help="Asset, animal, region or material subtype used to rank matches.")
    parser.add_argument("--fit", type=Path, help="Override with a verified PNG shape or fit image.")
    parser.add_argument("--view", type=str.lower, choices=("auto", "front", "side", "back", "top"), default="auto",
                        help="Requested orthographic camera for a 3D concept.")
    args = parser.parse_args()
    if args.kind == "texture" and not args.material:
        parser.error("--kind texture needs the intended --material")
    if len(args.material) > 2:
        parser.error("Choose the one or two materials that dominate the brief")
    if args.fit and (args.fit.suffix.casefold() != ".png" or not args.fit.resolve().is_file()):
        parser.error("--fit must be an existing PNG")

    references: list[dict[str, str]] = []
    warnings: list[str] = []
    shape_override = False
    if args.fit and args.kind != "texture":
        add_reference(references, str(args.fit.resolve()), "fit", "Use this exact fit, pose and axis.")
    try:
        if args.kind in {"environment", "prop"} and args.shape and not args.fit:
            shape = environment_shape(args.shape, args.subject)
            if shape:
                add_reference(references, shape, "shape", "Use construction and broad proportions. Make the design original.")
                shape_override = True
        context = args.race if args.kind == "equipment" else args.family if args.kind == "creature" else ""
        camera, inputs, resolver_warnings = select_typed(
            "SURFACE" if args.kind == "texture" else args.kind, args.subject, args.material, args.view, context or "",
        )
    except (ImportError, OSError, UnicodeError, csv.Error, ValueError) as error:
        parser.exit(1, f"The project reference resolver could not read its inputs. {error}\n")
    for path, guidance in inputs:
        role = typed_reference_role(path, guidance)
        if not (args.fit and role in {"fit", "anatomy", "shape"}) and not (shape_override and role == "shape"):
            add_reference(references, str(path), role, guidance)
    warnings.extend(resolver_warnings)
    if args.kind != "texture" and not any(
        item["role"] in {"fit", "shape", "anatomy"} for item in references
    ):
        warnings.append("No local fit or shape matched. Use an existing verified shape reference or pass --fit.")
    print(json.dumps({
        "kind": args.kind,
        "camera": camera,
        "references": references,
        "referenced_image_paths": [item["path"] for item in references],
        "warnings": warnings,
    }, ensure_ascii=False, indent=2))
    return 0 if references else 1


if __name__ == "__main__":
    sys.exit(main())
