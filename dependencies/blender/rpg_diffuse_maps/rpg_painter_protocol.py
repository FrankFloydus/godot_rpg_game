"""Versioned file handoff shared by the Blender and Painter add-ons."""

from datetime import datetime, timezone
import json
import os
from pathlib import Path, PureWindowsPath
import re
import tempfile
from uuid import uuid4


VERSION = 1
ROLES = ("base_color", "normal", "roughness", "metallic", "ao")
_ACTIVE = {"queued", "waiting", "working"}
_STATES = _ACTIVE | {"ready", "error"}
_JOB = re.compile(r"[0-9a-f]{32}")
_SHA256 = re.compile(r"[0-9a-f]{64}")


def new_job():
    return uuid4().hex


def queue_dir():
    override = os.environ.get("RPG_PAINTER_BRIDGE_QUEUE")
    if override:
        return Path(override).expanduser().resolve()
    root = os.environ.get("LOCALAPPDATA") or os.environ.get("XDG_STATE_HOME")
    state = Path(root) if root else Path.home() / ".local" / "state"
    return state / "GodotRPGGame" / "PainterBridge" / "v1"


def _write_json(path, data):
    path = Path(path)
    path.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.NamedTemporaryFile(
        mode="w", encoding="utf-8", prefix=".bridge-", suffix=".tmp",
        dir=path.parent, delete=False,
    ) as stream:
        temporary = Path(stream.name)
        try:
            json.dump(data, stream, ensure_ascii=False, indent=2)
            stream.write("\n")
            stream.flush()
            os.fsync(stream.fileno())
        except BaseException:
            stream.close()
            temporary.unlink(missing_ok=True)
            raise
    try:
        temporary.replace(path)
    finally:
        temporary.unlink(missing_ok=True)


def _read_json(path):
    try:
        with Path(path).open(encoding="utf-8") as stream:
            value = json.load(stream)
    except json.JSONDecodeError as error:
        raise ValueError(f"{Path(path).name} is not valid bridge JSON.") from error
    if not isinstance(value, dict) or value.get("version") != VERSION:
        raise ValueError(f"{Path(path).name} uses an unsupported Painter Bridge version.")
    return value


def _identifier(value):
    if not isinstance(value, str) or not _JOB.fullmatch(value):
        raise ValueError("Invalid Painter Bridge job ID.")
    return value


def resolve_file(manifest_path, relative):
    """Resolve an asset-relative path and reject escape through drive, parent or symlink."""
    if not isinstance(relative, str) or not relative.strip() or "\\" in relative:
        raise ValueError("Bridge paths must be relative to the Painter project folder.")
    item = Path(relative)
    if item.is_absolute() or PureWindowsPath(relative).drive or ".." in item.parts:
        raise ValueError("Bridge paths must stay inside the Painter project folder.")
    root = Path(manifest_path).resolve().parent
    path = (root / item).resolve()
    if not path.is_relative_to(root) or path == root:
        raise ValueError("Bridge paths must stay inside the Painter project folder.")
    return path


def _check_file(manifest_path, relative, suffix):
    path = resolve_file(manifest_path, relative)
    if path.suffix.casefold() != suffix or not path.is_file():
        raise ValueError(f"Missing or invalid Painter Bridge input {path.name}.")
    return path


def _validate_manifest(path, data):
    key = _identifier(data.get("job_id"))
    if Path(path).name != f"request-{key}.json":
        raise ValueError("The Painter input manifest does not match the job ID.")
    resolution = data.get("resolution")
    if type(resolution) is not int or resolution < 1:
        raise ValueError("The Painter project resolution must be a positive integer.")
    signature = data.get("mesh_signature")
    if not isinstance(signature, str) or not _SHA256.fullmatch(signature):
        raise ValueError("The Painter Bridge mesh signature is missing or invalid.")
    if not isinstance(data.get("material"), str) or not data["material"]:
        raise ValueError("The Painter Bridge material name is missing.")
    project = resolve_file(path, data.get("project"))
    if project.suffix.casefold() != ".spp" or project.parent != Path(path).resolve().parent:
        raise ValueError("Save the Painter project beside its input manifest.")
    mesh = _check_file(path, data.get("mesh"), ".fbx")
    input_folder = resolve_file(path, f"inputs/{key}")
    if mesh.parent != input_folder:
        raise ValueError("The FBX does not belong to this Painter Bridge request.")
    maps = data.get("maps")
    if not isinstance(maps, dict) or set(maps) != set(ROLES):
        raise ValueError("The Painter Bridge request needs all five PBR inputs.")
    if any(_check_file(path, maps[role], ".png").parent != input_folder for role in ROLES):
        raise ValueError("The source maps do not belong to this Painter Bridge request.")
    return data


def write_manifest(path, data):
    manifest = dict(data, version=VERSION)
    _validate_manifest(path, manifest)
    _write_json(path, manifest)


def read_manifest(path):
    return _validate_manifest(path, _read_json(path))


def _ticket_path(job_id):
    return queue_dir() / f"{_identifier(job_id)}.request.json"


def request_ticket(manifest_path):
    path = Path(manifest_path).resolve()
    data = read_manifest(path)
    ticket = _ticket_path(data["job_id"])
    _write_json(ticket, {"version": VERSION, "job_id": data["job_id"], "manifest": str(path)})
    return ticket


def read_request(ticket):
    data = _read_json(ticket)
    if Path(ticket).resolve() != _ticket_path(data.get("job_id")).resolve():
        raise ValueError("The Painter Bridge ticket does not match its mailbox job.")
    manifest = data.get("manifest")
    if not isinstance(manifest, str) or not Path(manifest).is_absolute():
        raise ValueError("The Painter Bridge ticket needs an absolute manifest path.")
    if Path(manifest).name != f"request-{data['job_id']}.json":
        raise ValueError("The Painter Bridge ticket points to a different job.")
    return data


def _status_path(ticket):
    ticket = Path(ticket)
    job = ticket.name.removesuffix(".request.json")
    return _ticket_path(job).with_name(f"{job}.status.json")


def write_status(ticket, state, message):
    if state not in _STATES:
        raise ValueError("Unknown Painter Bridge status.")
    path = _status_path(ticket)
    _write_json(path, {
        "version": VERSION, "state": state, "message": str(message),
        "updated": datetime.now(timezone.utc).isoformat(),
    })


def _read_status(ticket):
    try:
        result = _read_json(_status_path(ticket))
    except FileNotFoundError:
        return {"state": "queued", "message": "Waiting for Substance Painter."}
    if result.get("state") not in _STATES or not isinstance(result.get("message"), str):
        raise ValueError("Invalid Painter Bridge job status.")
    return result


def job_status(job):
    return _read_status(_ticket_path(job))


def pending_requests():
    """Enumerate incomplete tickets in queue order, including interrupted requests."""
    files = []
    for path in queue_dir().glob("*.request.json"):
        try:
            if _read_status(path)["state"] in _ACTIVE:
                files.append((path.stat().st_mtime_ns, path))
        except (OSError, ValueError):
            continue
    return [path for _, path in sorted(files)]


def write_return(manifest_path, maps):
    path = Path(manifest_path).resolve()
    manifest = read_manifest(path)
    project = resolve_file(path, manifest["project"])
    if set(maps) != set(ROLES):
        raise ValueError("The Painter return needs all five PBR output maps.")
    payload = {}
    return_folder = project.parent / "returns"
    for role, value in maps.items():
        file = Path(value).resolve()
        if not file.is_relative_to(return_folder) or not file.is_file() or file.suffix.casefold() != ".png":
            raise ValueError(f"Invalid staged Painter output for {role}.")
        payload[role] = file.relative_to(project.parent).as_posix()
    revision = Path(next(iter(maps.values()))).resolve().parent.name
    _identifier(revision)
    expected = return_folder / revision
    if any((project.parent / value).parent != expected for value in payload.values()):
        raise ValueError("The Painter export needs one shared revision directory.")
    pointer = project.with_suffix(".return.json")
    _write_json(pointer, {
        "version": VERSION, "job_id": manifest["job_id"], "revision": revision,
        "mesh_signature": manifest["mesh_signature"], "maps": payload,
    })
    return pointer


def read_return(project):
    project = Path(project).resolve()
    pointer = project.with_suffix(".return.json")
    data = _read_json(pointer)
    key = _identifier(data.get("job_id"))
    manifest = read_manifest(project.parent / f"request-{key}.json")
    if resolve_file(pointer, manifest["project"]) != project or data.get("mesh_signature") != manifest["mesh_signature"]:
        raise ValueError("The Painter return belongs to a different project or source mesh.")
    maps = data.get("maps")
    if not isinstance(maps, dict) or set(maps) != set(ROLES):
        raise ValueError("The Painter return needs all five PBR output maps.")
    files = {role: _check_file(pointer, maps[role], ".png") for role in ROLES}
    revision = data.get("revision")
    if not isinstance(revision, str) or not _JOB.fullmatch(revision):
        raise ValueError("The Painter return revision is missing or invalid.")
    folder = resolve_file(pointer, f"returns/{revision}")
    if any(file.parent != folder for file in files.values()):
        raise ValueError("The returned maps do not belong to the same Painter Bridge revision.")
    return data | {"maps": files}
