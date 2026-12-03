"""Run material-style cases through Blender's authenticated Generate Image node.

The JSON input is an array of cases or an object with a "cases" array. Required
case fields are id, workflow and prompt. Optional fields are subject, material,
view, count, edit, references, auto_references and comparison. Paths are absolute or relative
to the project root. References and comparison entries specify path and role.
Comparison images are for visual review only and are excluded from generation.
"""

import argparse
from hashlib import sha256
import json
import math
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys
import tempfile
import time


ROOT = Path(__file__).resolve().parents[2]
WORKFLOWS = {"CUSTOM", "EQUIPMENT", "PROP", "CREATURE", "ENVIRONMENT", "SURFACE"}
VIEWS = {"AUTO", "FRONT", "SIDE", "BACK", "TOP"}
FIELDS = {"id", "workflow", "prompt", "subject", "material", "view", "count", "edit", "references", "comparison",
          "auto_references"}
PNG_SIGNATURE = b"\x89PNG\r\n\x1a\n"


def positive_int(text):
    value = int(text)
    if value < 1:
        raise argparse.ArgumentTypeError("must be a positive integer")
    return value


def positive_seconds(text):
    value = float(text)
    if not math.isfinite(value) or value <= 0:
        raise argparse.ArgumentTypeError("must be a positive finite number")
    return value


def png_metadata(path):
    payload = path.read_bytes()
    if not payload.startswith(PNG_SIGNATURE) or payload[12:16] != b"IHDR" or len(payload) < 33:
        raise ValueError(f"{path} is not a PNG image.")
    size = [int.from_bytes(payload[pos:pos + 4], "big") for pos in (16, 20)]
    if not all(size):
        raise ValueError(f"{path} has invalid image dimensions.")
    return {"size": size, "sha256": sha256(payload).hexdigest()}


def image_path(value):
    if not isinstance(value, str) or not value.strip():
        raise ValueError("An input image path must be a non-empty string.")
    path = (ROOT / Path(value).expanduser()).resolve(strict=True)
    png_metadata(path)
    return path


def reference_list(case, field):
    items = case.get(field, [])
    if not isinstance(items, list):
        raise ValueError(f"{field} must be an array of PNG paths and roles.")
    result = []
    for entry in items:
        if not isinstance(entry, dict) or set(entry) != {"path", "role"}:
            raise ValueError(f"Every {field} entry needs path and role.")
        if not isinstance(entry["role"], str) or not entry["role"].strip():
            raise ValueError(f"Every {field} entry needs a non-empty visual role.")
        result.append((image_path(entry["path"]), entry["role"].strip()))
    if len({path for path, _ in result}) != len(result):
        raise ValueError(f"{field} lists an image more than once.")
    return result


def load_cases(path):
    raw = json.loads(path.read_text(encoding="utf-8-sig"))
    cases = raw.get("cases") if isinstance(raw, dict) else raw
    if not isinstance(cases, list) or not cases:
        raise ValueError("Provide at least one benchmark case.")
    ids = set()
    for case in cases:
        if not isinstance(case, dict) or set(case) - FIELDS:
            raise ValueError(f"Invalid case fields: {case!r}")
        label = case.get("id")
        if not isinstance(label, str) or not re.fullmatch(r"[a-z0-9][a-z0-9_-]*", label) or label in ids:
            raise ValueError(f"Case id must be unique and use lowercase letters, digits, hyphens or underscores: {label!r}")
        ids.add(label)
        try:
            for field in ("prompt", "subject", "material", "view", "workflow"):
                if field in case and not isinstance(case[field], str):
                    raise ValueError(f"{field} must be a string.")
            if not case.get("prompt", "").strip():
                raise ValueError("prompt cannot be empty.")
            case["workflow"] = case.get("workflow", "").upper()
            case["view"] = case.get("view", "AUTO").upper()
            case["count"] = case.get("count", 1)
            case["auto_references"] = case.get("auto_references", True)
            if case["workflow"] not in WORKFLOWS or case["view"] not in VIEWS:
                raise ValueError("Use a supported Blender workflow and view.")
            if type(case["count"]) is not int or case["count"] < 1:
                raise ValueError("count must be a positive integer.")
            if not isinstance(case["auto_references"], bool):
                raise ValueError("auto_references must be true or false.")
            case["edit"] = image_path(case["edit"]) if case.get("edit") else None
            case["references"] = reference_list(case, "references")
            case["comparison"] = reference_list(case, "comparison")
            if case["edit"] in {path for path, _ in case["references"]}:
                raise ValueError("An edit target must appear only in edit.")
            if len(case["references"]) + bool(case["edit"]) > 5:
                raise ValueError("The Generate Image node accepts up to five inputs including the edit target.")
        except (OSError, ValueError) as error:
            raise ValueError(f"{label}: {error}") from error
    return cases


def record_input(path, role):
    return {"source": str(path), "role": role, **png_metadata(path)}


def snapshot_input(source, path, target):
    shutil.copyfile(path, target)
    if png_metadata(target) != {"size": source["size"], "sha256": source["sha256"]}:
        raise ValueError(f"{path.name} changed between preflight and generation.")
    source["snapshot"] = str(target)


def write_report(folder, report):
    pending = folder / "report.json.tmp"
    pending.write_text(json.dumps(report, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
    pending.replace(folder / "report.json")


def configure_case(bpy, addon, graph, case, index):
    node = graph.nodes.new("AIPW_GenerateImage")
    node.name = node.label = case["id"]
    node.location = (index * 440, 160)
    node.workflow, node.view, node.count = (case[field] for field in ("workflow", "view", "count"))
    node.subject, node.material = (case.get(field, "") for field in ("subject", "material"))
    node.auto_references = case["auto_references"]
    node.prompt = case["prompt"]
    addon.prompt_editor.ensure_prompt(node)
    if case["edit"]:
        node.edit_image = bpy.data.images.load(str(case["edit"]), check_existing=True)
        node.edit_image.pack()
    if case["references"]:
        inputs = graph.nodes.new("AIPW_ImageReferences")
        inputs.location = (node.location.x, -280)
        for i, (path, role) in enumerate(case["references"]):
            item = inputs.items[0] if i == 0 else inputs.items.add()
            item.image = bpy.data.images.load(str(path), check_existing=True)
            if not item.image.packed_file:
                item.image.pack()
            item.role = role
        graph.links.new(inputs.outputs[0], node.inputs["References"])
    return node


def preflight(addon, node, case):
    context = addon.build_context(
        ROOT, kind=node.workflow,
        subject=node.subject.strip() or next(line.strip() for line in case["prompt"].splitlines() if line.strip()),
        brief=case["prompt"], material=node.material, view=node.view, editing=bool(case["edit"]),
        auto_references=node.auto_references,
    )
    refs = [(case["edit"], "Edit target")] if case["edit"] else []
    refs.extend(case["references"])
    refs.extend(context.references)
    inputs = []
    hashes = set()
    for path, role in refs:
        record = record_input(path, role)
        if record["sha256"] in hashes:
            continue
        hashes.add(record["sha256"])
        inputs.append(record)
        if len(inputs) == addon._MAX_TOOL_INPUT_IMAGES:
            break
    if node.workflow == "EQUIPMENT" and not inputs:
        raise ValueError(f"{case['id']}: Equipment needs a matching or explicit PNG reference.")
    return {
        "id": case["id"], "status": "planned", "workflow": node.workflow, "view": node.view,
        "count": node.count, "subject": node.subject, "material": node.material, "prompt": case["prompt"],
        "auto_references": node.auto_references,
        "workflow_context": context.instructions, "warnings": list(context.warnings),
        "inputs": inputs,
        "comparison": [record_input(path, role) for path, role in case["comparison"]],
        "outputs": [],
        "visual_review": {
            "status": "pending",
            "checks": ["Compare material crop at full resolution and gameplay size.",
                       "Inspect relevant overlaps, surface wear, pigment structure and tile continuity."],
        },
    }


def start_case(addon, node, record, folder):
    addon._start(node)
    key = addon._key(node)
    try:
        running = addon._jobs[key]
        bundle = folder / record["id"] / "inputs"
        bundle.mkdir(parents=True)
        staged = [path for path, _ in running.references]
        if running.edit:
            staged.insert(0, running.edit)
        record["workflow_context"] = running.instructions
        for i, (source, path, name) in enumerate(zip(record["inputs"], staged, running.reference_names, strict=True), 1):
            snapshot_input(source, path, bundle / f"{i:02d}.png")
            source["blender_name"] = name
        if record["comparison"]:
            comparison = bundle.parent / "comparison"
            comparison.mkdir()
            for i, source in enumerate(record["comparison"], 1):
                snapshot_input(source, Path(source["source"]), comparison / f"{i:02d}.png")
        record["status"] = "generating"
        record["turn_texts"] = []
    except Exception:
        addon._stop(key)
        raise
    return key


def collect_outputs(node, record, folder):
    if not node.candidates:
        record.update(status="failed", error=node.status or "The node returned no images.")
        return
    bundle = folder / record["id"]
    bundle.mkdir(exist_ok=True)
    for number, result in enumerate(node.candidates, 1):
        image = result.image
        path = bundle / f"candidate-{number:02d}.png"
        path.write_bytes(bytes(image.packed_file.data))
        record["outputs"].append({"path": str(path), **png_metadata(path)})
    record["status"] = "generated"


def run_queue(addon, work, options, report):
    waiting = iter(work)
    active = {}
    try:
        exhausted = False
        while active or not exhausted:
            while len(active) < options.parallel and not exhausted:
                item = next(waiting, None)
                if item is None:
                    exhausted = True
                    break
                node, record = item
                try:
                    key = start_case(addon, node, record, options.output)
                    active[key] = (node, record, time.monotonic() + options.timeout)
                    print(f"{record['id']}: started", flush=True)
                except (OSError, RuntimeError, ValueError) as error:
                    record.update(status="failed", error=str(error))
                write_report(options.output, report)
            for key, (node, record, deadline) in list(active.items()):
                running = addon._jobs.get(key)
                if running is not None:
                    # Preserve the literal text delivered by the built-in Codex job for each candidate.
                    texts = record["turn_texts"]
                    if len(texts) == len(running.images):
                        texts.append([item["text"] for item in running.job._turn_input if item["type"] == "text"])
                        write_report(options.output, report)
                    if time.monotonic() < deadline:
                        continue
                    addon._stop(key, f"Timed out after {options.timeout:g} seconds.")
                collect_outputs(node, record, options.output)
                del active[key]
                write_report(options.output, report)
                print(f"{record['id']}: {record['status']}", flush=True)
            if active:
                addon._poll_jobs()
                time.sleep(0.15)
    finally:
        for key in active:
            addon._stop(key)


def blender_worker(options):
    import bpy

    sys.path.insert(0, str(ROOT / "dependencies" / "blender"))
    import ai_pipeline_workflow as addon

    cases = load_cases(options.cases)
    if options.case_id:
        selected = set(options.case_id)
        unknown = selected - {case["id"] for case in cases}
        if unknown:
            raise ValueError(f"Unknown benchmark case IDs: {', '.join(sorted(unknown))}.")
        cases = [case for case in cases if case["id"] in selected]
    addon.register()
    installed = bpy.context.preferences.addons.get("ai_pipeline_workflow")
    if installed is None:
        installed = bpy.context.preferences.addons.new()
        installed.module = "ai_pipeline_workflow"
    installed.preferences.project_folder = str(ROOT)
    graph = bpy.data.node_groups.new("Material Style Probe", "AIPW_NodeTree")
    work = []
    for index, case in enumerate(cases):
        node = configure_case(bpy, addon, graph, case, index)
        work.append((node, preflight(addon, node, case)))
    report = {
        "mode": "dry-run" if options.dry_run else "generate",
        "cases_file": str(options.cases), "cases_file_sha256": sha256(options.cases.read_bytes()).hexdigest(),
        "blender_version": bpy.app.version_string, "addon_version": list(addon.bl_info["version"]),
        "cases": [record for _, record in work],
    }
    write_report(options.output, report)
    if not options.dry_run:
        run_queue(addon, work, options, report)
        if options.save_blend:
            bpy.ops.wm.save_as_mainfile(filepath=str(options.output / "material-style-probe.blend"))
        if any(record["status"] != "generated" for _, record in work):
            raise RuntimeError(f"One or more generations failed. See {options.output / 'report.json'}.")
    print(f"Material style report: {options.output / 'report.json'}", flush=True)


def parse_args(argv):
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--cases", required=True, type=Path, help="JSON file describing benchmark cases")
    parser.add_argument("--case-id", action="append", default=[], help="Run one ID from the case file; repeat to select multiple")
    parser.add_argument("--output", required=True, type=Path, help="New or empty report/output folder")
    parser.add_argument("--blender", type=Path, help="Blender executable, defaults to PATH or the standard Windows 4.2 install")
    parser.add_argument("--parallel", type=positive_int, default=1, help="Concurrent cases, default 1")
    parser.add_argument("--timeout", type=positive_seconds, default=900, help="Timeout in seconds per case, default 900")
    parser.add_argument("--dry-run", action="store_true", help="Resolve and hash references inside Blender without calling ImageGen")
    parser.add_argument("--save-blend", action="store_true", help="Save a separate benchmark .blend with packed outputs")
    options = parser.parse_args(argv)
    options.cases = options.cases.resolve()
    options.output = options.output.resolve()
    return options


def run_blender(options):
    blender = options.blender or shutil.which("blender")
    if blender is None and os.name == "nt":
        blender = Path(os.environ.get("ProgramFiles", r"C:\Program Files")) / "Blender Foundation/Blender 4.2/blender.exe"
    if blender is None or not Path(blender).is_file():
        raise ValueError("Blender executable not found. Pass --blender.")
    if options.output.exists() and (not options.output.is_dir() or any(options.output.iterdir())):
        raise ValueError(f"Output directory must be new or empty: {options.output}")
    options.output.mkdir(parents=True, exist_ok=True)
    command = [
        str(Path(blender).resolve()), "--background", "--factory-startup", "--python-exit-code", "1",
        "--python", str(Path(__file__).resolve()), "--", "--cases", str(options.cases),
        "--output", str(options.output), "--parallel", str(options.parallel), "--timeout", str(options.timeout),
    ]
    for case_id in options.case_id:
        command.extend(("--case-id", case_id))
    if options.dry_run:
        command.append("--dry-run")
    if options.save_blend:
        command.append("--save-blend")
    with tempfile.TemporaryDirectory(prefix="blender-material-style-probe-") as directory:
        environment = os.environ.copy()
        for resource in ("CONFIG", "SCRIPTS", "DATAFILES", "EXTENSIONS"):
            environment[f"BLENDER_USER_{resource}"] = str(Path(directory) / resource.lower())
        return subprocess.run(command, cwd=ROOT, env=environment, check=False).returncode


if __name__ == "__main__":
    if "--" in sys.argv:
        blender_worker(parse_args(sys.argv[sys.argv.index("--") + 1:]))
    else:
        try:
            sys.exit(run_blender(parse_args(sys.argv[1:])))
        except (OSError, ValueError) as error:
            sys.exit(str(error))
