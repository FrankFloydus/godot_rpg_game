"""Run NumPy preview work independently of Blender's UI and data API."""

import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
from weakref import finalize

import numpy as np


_CORE_ROLES = ("normal", "roughness", "ao", "height")
_ROLES = (*_CORE_ROLES, "metallic")


def _terminate(process):
    if process.poll() is None:
        try:
            process.terminate()
        except ProcessLookupError:
            pass


def _cleanup(scratch, processes):
    for process in processes:
        if process.stdin is not None:
            process.stdin.close()
        _terminate(process)
    for process in processes:
        try:
            process.wait(timeout=0.25)
        except subprocess.TimeoutExpired:
            process.kill()
            process.wait()
    processes.clear()
    scratch.cleanup()


def _bundled_python():
    executable = Path(sys.executable)
    if executable.stem.lower().startswith("python") and executable.is_file():
        return executable

    prefix = Path(sys.prefix)
    candidates = (
        prefix / "bin" / "python.exe",
        prefix / "bin" / f"python{sys.version_info.major}.{sys.version_info.minor}",
        prefix / "bin" / "python3",
        prefix / "python.exe",
    )
    for candidate in candidates:
        if candidate.is_file():
            return candidate
    raise RuntimeError("Blender's bundled Python executable was not found.")


class PreviewWorker:
    """Calculate previews outside Blender using cached input images.

    A persistent worker can reuse NumPy for fast, low-resolution previews.
    While it is busy, only the newest pending request is retained.
    """

    def __init__(self, source_pixels, *, mask_pixels=None, python_path=None, persistent=False):
        source_pixels = np.asarray(source_pixels, dtype=np.float32)
        if source_pixels.ndim != 3 or source_pixels.shape[-1] != 3 or source_pixels.size == 0:
            raise ValueError("The preview source must be a non-empty RGB image.")
        if mask_pixels is not None:
            mask_pixels = np.asarray(mask_pixels, dtype=np.float32)
            if mask_pixels.shape != source_pixels.shape[:2]:
                raise ValueError("The metallic mask must match the preview dimensions and have one channel.")

        self._python = Path(python_path) if python_path else _bundled_python()
        self._shape = source_pixels.shape[:2]
        self._scratch = tempfile.TemporaryDirectory(prefix="rpg-diffuse-preview-")
        self._root = Path(self._scratch.name)
        self._input = self._root / "diffuse.npy"
        self._mask = self._root / "mask.npy"
        self._processes = set()
        self._persistent = persistent
        self._process = None
        self._pending = None
        self._job = None
        self._retired = []
        self._serial = 0
        self._closed = False
        try:
            np.save(self._input, source_pixels, allow_pickle=False)
            if mask_pixels is not None:
                np.save(self._mask, mask_pixels, allow_pickle=False)
            if persistent:
                self._process = self._launch(self._root, stdin=subprocess.PIPE, log_path=self._root / "worker.log")
        except OSError as error:
            self._scratch.cleanup()
            raise RuntimeError(f"Could not initialize the texture preview worker: {error}") from error
        # Closing and garbage collection must stop children before Windows can
        # remove their memory maps. The finalizer retains no reference to self.
        self._cleanup = finalize(self, _cleanup, self._scratch, self._processes)

    @property
    def busy(self):
        """A result can still be collected, even after its process finishes."""
        return self._job is not None

    def _reap_retired(self):
        running = []
        for process, directory, roles in self._retired:
            if process.poll() is None:
                running.append((process, directory, roles))
            else:
                self._processes.discard(process)
                shutil.rmtree(directory, ignore_errors=True)
        self._retired = running

    def _supersede(self):
        previous, self._job = self._job, None
        if previous is None:
            return
        process, directory, _ = previous
        if process.poll() is None:
            _terminate(process)
            self._retired.append(previous)
        else:
            self._processes.discard(process)
            shutil.rmtree(directory, ignore_errors=True)

    def submit(self, params, roles=None, *, metallic_params=None):
        if self._closed:
            raise RuntimeError("This preview worker has been closed.")
        if roles is None:
            roles = _CORE_ROLES if metallic_params is None else _ROLES
        elif isinstance(roles, str):
            roles = (roles,)
        else:
            roles = tuple(dict.fromkeys(roles))
        if not roles or any(role not in _ROLES for role in roles):
            raise ValueError("Request one or more valid material maps.")
        request = json.dumps({"params": params, "metallic_params": metallic_params, "roles": roles}, allow_nan=False)
        if self._persistent and self._job is not None:
            self._pending = (request, roles)
            return
        if not self._persistent:
            self._supersede()
            self._reap_retired()
        self._start_job(request, roles)

    def _launch(self, directory, *, stdin, log_path):
        env = dict(os.environ)
        env.pop("PYTHONHOME", None)
        env.pop("PYTHONPATH", None)
        env["OPENBLAS_NUM_THREADS"] = "1"
        env["OMP_NUM_THREADS"] = "1"
        flags = 0
        if os.name == "nt":
            flags = subprocess.CREATE_NO_WINDOW | subprocess.BELOW_NORMAL_PRIORITY_CLASS
        with log_path.open("wb") as log:
            process = subprocess.Popen(
                [str(self._python), "-B", str(Path(__file__).resolve()), str(self._root), str(directory)],
                env=env,
                stdin=stdin,
                stdout=log,
                stderr=subprocess.STDOUT,
                creationflags=flags,
                bufsize=0,
            )
        self._processes.add(process)
        return process

    def _start_job(self, request, roles):
        self._serial += 1
        directory = self._root / str(self._serial)
        try:
            directory.mkdir()
            (directory / "request.json").write_text(request, encoding="utf-8")
            if self._persistent:
                if self._process is None or self._process.poll() is not None:
                    if self._process is not None:
                        self._process.stdin.close()
                        self._processes.discard(self._process)
                    self._process = self._launch(self._root, stdin=subprocess.PIPE, log_path=self._root / "worker.log")
                process = self._process
                process.stdin.write(f"{directory.name}\n".encode("ascii"))
                process.stdin.flush()
            else:
                process = self._launch(directory, stdin=subprocess.DEVNULL, log_path=directory / "worker.log")
        except OSError as error:
            shutil.rmtree(directory, ignore_errors=True)
            raise RuntimeError(f"Could not start Blender's texture preview worker: {error}") from error
        self._job = (process, directory, roles)

    def poll(self):
        """Return the newest job's maps, or None without waiting for it."""
        self._reap_retired()
        if self._job is None:
            return None
        process, directory, roles = self._job
        status = process.poll()
        if status is None and (not self._persistent or not (directory / "done").exists()):
            return None

        self._job = None
        if not self._persistent:
            self._processes.discard(process)
        try:
            if status not in (0, None):
                self._pending = None
                log_dir = self._root if self._persistent else directory
                log = (log_dir / "worker.log").read_text(encoding="utf-8", errors="replace")
                details = log.strip().splitlines()
                reason = details[-1] if details else f"Python exited with status {status}"
                raise RuntimeError(f"Could not calculate texture preview: {reason}")

            if self._pending is not None:
                pending, self._pending = self._pending, None
                self._start_job(*pending)
                return None

            error_path = directory / "error.txt"
            if error_path.exists():
                raise RuntimeError(f"Could not calculate texture preview: {error_path.read_text(encoding='utf-8')}")

            maps = {}
            for role in roles:
                values = np.load(directory / f"{role}.npy", allow_pickle=False)
                shape = (*self._shape, 3) if role == "normal" else self._shape
                if values.dtype != np.float32 or values.shape != shape:
                    raise RuntimeError(f"The preview returned invalid {role} map data.")
                maps[role] = values
            return maps
        except (OSError, ValueError) as error:
            raise RuntimeError(f"Could not read the generated preview: {error}") from error
        finally:
            shutil.rmtree(directory, ignore_errors=True)

    def close(self):
        if self._closed:
            return
        self._closed = True
        self._cleanup()
        self._process = None
        self._job = None
        self._pending = None
        self._retired.clear()


def _render_job(directory, diffuse, mask):
    # This file is also the standalone child entry point. The package's
    # __init__ imports bpy, so the child imports only the sibling math module.
    request = json.loads((directory / "request.json").read_text(encoding="utf-8"))
    roles = tuple(role for role in request["roles"] if role in _CORE_ROLES)
    maps = {}
    if roles:
        from map_math import generate_maps

        maps = generate_maps(diffuse, roles=roles, **request["params"])
    if "metallic" in request["roles"]:
        from metallic_map import generate_metallic

        params = {"mode": "CONSTANT", **(request["metallic_params"] or {})}
        values = generate_metallic(diffuse, mask=mask, **params)
        maps["metallic"] = np.full(diffuse.shape[:2], values, dtype=np.float32) if np.isscalar(values) else values
    for role, values in maps.items():
        np.save(directory / f"{role}.npy", values, allow_pickle=False)


def _run_worker(root, directory):
    root, directory = Path(root), Path(directory)
    diffuse = np.load(root / "diffuse.npy", mmap_mode="r", allow_pickle=False)
    mask_file = root / "mask.npy"
    mask = np.load(mask_file, mmap_mode="r", allow_pickle=False) if mask_file.is_file() else None
    if root != directory:
        _render_job(directory, diffuse, mask)
        return

    for line in sys.stdin:
        job_directory = root / line.strip()
        try:
            _render_job(job_directory, diffuse, mask)
        except Exception as error:
            (job_directory / "error.txt").write_text(f"{type(error).__name__}: {error}", encoding="utf-8")
        (job_directory / "done").touch()


if __name__ == "__main__":
    _run_worker(*sys.argv[1:])
