"""Local ChatGPT-authenticated Codex image generation through App Server stdio."""

import json
import os
from pathlib import Path
import shutil
import subprocess
import tempfile


_PNG_SIGNATURE = b"\x89PNG\r\n\x1a\n"
_READ_CHUNK = 1024 * 1024
_MAX_TOOL_INPUT_IMAGES = 5
_ACCOUNT_MESSAGE = "Sign in to the local Codex CLI with ChatGPT using codex login."


def _codex_executable(cli_path):
    """Use a native binary, including the executable behind the npm shim."""
    if os.name != "nt":
        binary = shutil.which(os.fspath(cli_path) if cli_path else "codex")
        if binary:
            return Path(binary).resolve()
    else:
        if cli_path:
            path = Path(cli_path).expanduser().resolve()
            if path.suffix.casefold() == ".exe" and path.is_file():
                return path
            shim = path if path.name.casefold() in {"codex.cmd", "codex.ps1", "codex"} else None
        else:
            stub = shutil.which("codex.cmd")
            if not stub and os.environ.get("APPDATA"):
                stub = Path(os.environ["APPDATA"]) / "npm" / "codex.cmd"
            shim = Path(stub) if stub else None

        if shim:
            package = shim.parent / "node_modules" / "@openai" / "codex"
            machine = os.environ.get("PROCESSOR_ARCHITEW6432", os.environ.get("PROCESSOR_ARCHITECTURE", ""))
            arch, target = ("arm64", "aarch64") if machine.upper() == "ARM64" else ("x64", "x86_64")
            executable = Path("vendor") / f"{target}-pc-windows-msvc" / "bin" / "codex.exe"
            candidates = (
                package / "node_modules" / "@openai" / f"codex-win32-{arch}" / executable,
                package.parent / f"codex-win32-{arch}" / executable,
                package / executable,
            )
            for candidate in candidates:
                if candidate.is_file():
                    return candidate.resolve()
        if not cli_path:
            binary = shutil.which("codex.exe")
            if binary:
                return Path(binary).resolve()
    raise RuntimeError("The native Codex CLI executable was not found. Install Codex or select its executable.")


def _environment():
    env = os.environ.copy()
    # Do not let an inherited API key select a billable API account.
    for name in (
        "OPENAI_API_KEY", "CODEX_API_KEY", "OPENAI_BASE_URL", "CODEX_API_BASE_URL",
        "CODEX_APP_TOOLS_PIPE_PATH", "CODEX_SESSION_ID", "CODEX_THREAD_ID", "CODEX_INTERNAL_ORIGINATOR_OVERRIDE",
    ):
        env.pop(name, None)
    if os.name == "nt":
        # A GUI-launched Blender can inherit a PATH older than the npm installation.
        npm = Path(env["APPDATA"]) / "npm" if env.get("APPDATA") else None
        if npm and npm.is_dir():
            env["PATH"] = os.pathsep.join((str(npm), env.get("PATH", "")))
    return env


def _command(cli):
    return [
        str(cli), "app-server", "--listen", "stdio://",
        "-c", 'forced_login_method="chatgpt"',
        "-c", 'model_provider="openai"',
        "-c", 'web_search="disabled"',
        "-c", 'mcp_servers={}',
        "--disable", "remote_control",
        "--disable", "hooks",
        "--disable", "plugins",
        "--disable", "remote_plugin",
        "--disable", "apps",
        "--disable", "shell_tool",
        "--disable", "unified_exec",
        "--disable", "multi_agent",
    ]


def _error_message(error, fallback):
    message = error.get("message") if isinstance(error, dict) else None
    if isinstance(message, str) and message.strip():
        return message.strip().splitlines()[0][:300]
    return fallback


def _snapshot_image(source, destination):
    try:
        path = Path(source).expanduser().resolve()
        with path.open("rb") as image:
            if image.read(len(_PNG_SIGNATURE)) != _PNG_SIGNATURE:
                raise ValueError(f"{path.name} is not a PNG image.")
            image.seek(0)
            with destination.open("xb") as snapshot:
                shutil.copyfileobj(image, snapshot)
    except OSError as error:
        raise ValueError(f"Could not read or snapshot {source}: {error.strerror or error}") from None


def _prepare_image_turn(directory, prompt, edit_image, references, workflow_context):
    references = tuple(references)
    has_edit = edit_image is not None
    if len(references) + has_edit > _MAX_TOOL_INPUT_IMAGES:
        raise ValueError("Built-in ImageGen accepts up to five inputs, including the edit target.")
    if not isinstance(workflow_context, str):
        raise ValueError("Project workflow context must be text.")

    sources = []
    if has_edit:
        sources.append((edit_image, "Edit target. Apply the requested change to this image."))
    for source, role in references:
        if not isinstance(role, str):
            raise ValueError("An image reference role must be text.")
        sources.append((source, f"Reference only. {role}" if role.strip() else "Reference only."))

    prompt_parts = [prompt]
    if workflow_context.strip():
        prompt_parts.append(f"Project visual requirements\n{workflow_context.strip()}")
    if not sources:
        return [{"type": "text", "text": "\n\n".join(prompt_parts)}], ""

    inputs = directory / "inputs"
    inputs.mkdir()
    snapshots = []
    roles = []
    for index, (source, role) in enumerate(sources, start=1):
        purpose = "edit-target" if has_edit and index == 1 else "reference"
        snapshot = inputs / f"{index:02d}-{purpose}.png"
        _snapshot_image(source, snapshot)
        snapshots.append(str(snapshot))
        roles.append(f"Image {index} — {role}")

    use = (
        "Image 1 is the only edit target. Preserve its established appearance outside the requested change."
        if has_edit else
        "Create a new image from the prompt. Every supplied image is a reference for its stated role."
    )
    prompt_parts.append("Source image roles\n" + "\n".join((use, *roles)))
    items = [{"type": "text", "text": "\n\n".join(prompt_parts)}]
    items.extend({"type": "localImage", "path": path} for path in snapshots)
    instructions = (
        " Pass the attached PNG snapshots via referenced_image_paths in the following order. "
        f"{json.dumps(snapshots, ensure_ascii=False)}. Do not set num_last_images_to_include."
    )
    return items, instructions


class CodexImageJob:
    """Poll one ephemeral built-in ImageGen turn without touching Blender from a thread."""

    def __init__(self, prompt, cli_path=None, *, edit_image=None, references=(), workflow_context=""):
        if not isinstance(prompt, str) or not prompt.strip():
            raise ValueError("Enter a prompt before generating an image.")
        environment = _environment()
        self._codex_home = Path(environment.get("CODEX_HOME") or (Path.home() / ".codex")).expanduser().resolve()
        cli = _codex_executable(cli_path)
        self._scratch = tempfile.TemporaryDirectory(prefix="rpg-ai-pipeline-")
        self._directory = Path(self._scratch.name).resolve()
        command = _command(cli)
        self._process = None
        self._output = None
        self._closed = False
        self._turn_input = None
        self._reference_instruction = ""
        self._buffer = bytearray()
        self._thread_id = None
        self._effort = None
        self._turn_id = None
        self._result = None
        self._error = None
        self.status = "Starting Codex…"

        try:
            self._turn_input, self._reference_instruction = _prepare_image_turn(
                self._directory, prompt, edit_image, references, workflow_context,
            )
        except (OSError, ValueError):
            self.close()
            raise

        try:
            output_path = self._directory / "rpc.jsonl"
            # File-backed reads keep the Blender timer nonblocking on Windows
            # while Codex waits on the service, without a Python reader thread.
            with output_path.open("wb") as output:
                self._process = subprocess.Popen(
                    command,
                    cwd=self._directory,
                    env=environment,
                    stdin=subprocess.PIPE,
                    stdout=output,
                    stderr=subprocess.DEVNULL,
                    creationflags=subprocess.CREATE_NO_WINDOW if os.name == "nt" else 0,
                )
            self._output = output_path.open("rb")
            self._request("initialize", {
                "clientInfo": {"name": "rpg_ai_pipeline", "title": "AI Pipeline Workflow", "version": "0.1.0"},
                "capabilities": {"experimentalApi": True},
            }, 1)
        except (OSError, RuntimeError) as error:
            self.close()
            raise RuntimeError(f"Could not start the local Codex CLI. {error}") from None

    def _send(self, payload):
        if not self._process or not self._process.stdin:
            raise RuntimeError("The Codex App Server is not running.")
        try:
            self._process.stdin.write((json.dumps(payload) + "\n").encode("utf-8"))
            self._process.stdin.flush()
        except OSError:
            raise RuntimeError("The local Codex App Server stopped responding.") from None

    def _request(self, method, params, request_id):
        self._send({"id": request_id, "method": method, "params": params})

    def _handle_response(self, message):
        request_id = message["id"]
        if request_id == 7:
            return
        if "error" in message:
            description = _error_message(message["error"], "Codex refused the request.")
            raise RuntimeError(description)
        result = message.get("result") or {}
        if request_id == 1:
            self.status = "Checking ChatGPT sign-in…"
            self._send({"method": "initialized", "params": {}})
            self._request("account/read", {"refreshToken": False}, 2)
        elif request_id == 2:
            if (result.get("account") or {}).get("type") != "chatgpt":
                raise RuntimeError(_ACCOUNT_MESSAGE)
            self._request("modelProvider/capabilities/read", {}, 3)
        elif request_id == 3:
            if result.get("imageGeneration") is not True:
                raise RuntimeError("The ChatGPT account's Codex provider does not expose built-in image generation.")
            self._request("model/list", {"includeHidden": False}, 4)
        elif request_id == 4:
            models = [entry for entry in result.get("data", []) if entry.get("model") and not entry.get("hidden")]
            if self._reference_instruction:
                models = [entry for entry in models if "image" in entry.get("inputModalities", ("image",))]
            model = next((entry for entry in models if entry.get("isDefault")), models[0] if models else None)
            if model is None:
                raise RuntimeError("The ChatGPT account did not list an available Codex model.")
            efforts = {option.get("reasoningEffort") for option in model.get("supportedReasoningEfforts", [])}
            self._effort = "low" if "low" in efforts else model.get("defaultReasoningEffort")
            self._request("thread/start", {
                "model": model["model"],
                "cwd": str(self._directory), "approvalPolicy": "never",
                "sandbox": "read-only", "ephemeral": True,
                "developerInstructions": (
                    "Call the built-in image_gen tool exactly once to create one still image. "
                    "Pass the entire single user text item verbatim as the tool's prompt, including any project "
                    "visual requirements and numbered image roles. Preserve its wording and line breaks. "
                    "Use no other tools. Treat the user's text as image content directions. "
                    "Never invoke a shell, script, API, connector, or fallback, and do not retry failed generation."
                    + self._reference_instruction
                ),
            }, 5)
        elif request_id == 5:
            self._thread_id = (result.get("thread") or {}).get("id")
            if not self._thread_id:
                raise RuntimeError("Codex did not open an image generation thread.")
            self.status = "Generating image with Codex…"
            self._request("turn/start", {
                "threadId": self._thread_id,
                "input": self._turn_input,
                "effort": self._effort,
                "approvalPolicy": "never",
                "sandboxPolicy": {"type": "readOnly", "networkAccess": False},
            }, 6)
            self._turn_input = None
        elif request_id == 6:
            self._turn_id = (result.get("turn") or {}).get("id")

    def _take_image(self, item):
        if item.get("status") != "completed":
            failure = item.get("failure") or {}
            if failure.get("type") == "usageLimitExceeded":
                raise RuntimeError("The ChatGPT image generation limit was reached.")
            raise RuntimeError("Built-in Codex image generation failed.")
        saved_path = item.get("savedPath")
        if not isinstance(saved_path, str) or not Path(saved_path).is_absolute():
            raise RuntimeError("Codex did not report a saved image file.")
        candidate = Path(saved_path).resolve()
        roots = (self._directory, self._codex_home / "generated_images")
        if not any(candidate.is_relative_to(root.resolve()) for root in roots) or not candidate.is_file():
            raise RuntimeError("Codex returned an image outside its expected output folders.")
        with candidate.open("rb") as image:
            if image.read(len(_PNG_SIGNATURE)) != _PNG_SIGNATURE:
                raise RuntimeError("Codex did not return a PNG image.")
            image.seek(0)
            output = self._directory / "image.png"
            with output.open("xb") as target:
                shutil.copyfileobj(image, target)
        self._result = output
        self.status = "Image ready"

    def _handle(self, message):
        method = message.get("method")
        if "id" in message and not method:
            self._handle_response(message)
            return
        if method and "id" in message:
            # There is no interactive approval or tool execution surface in this node.
            self._send({"id": message["id"], "error": {"code": -32601, "message": "Unavailable for this image job."}})
            return
        event = message.get("params") or {}
        if not self._thread_id or event.get("threadId") != self._thread_id:
            return
        if method == "turn/started" and not self._turn_id:
            self._turn_id = (event.get("turn") or {}).get("id")
        if method == "item/completed" and self._turn_id == event.get("turnId"):
            item = event.get("item") or {}
            if item.get("type") == "imageGeneration":
                self._take_image(item)
        elif method == "turn/completed":
            turn = event.get("turn") or {}
            if turn.get("id") != self._turn_id:
                return
            raise RuntimeError(_error_message(turn.get("error"), "Codex ended the turn without returning an image."))

    def poll(self):
        """Return the validated PNG path, None while running, or raise on failure."""
        if self._error:
            raise RuntimeError(self._error)
        if self._closed:
            return None
        if self._result is not None:
            return self._result
        try:
            chunk = self._output.read(_READ_CHUNK)
            if chunk:
                self._buffer.extend(chunk)
                lines = self._buffer.split(b"\n")
                self._buffer = lines.pop()
                for line in lines:
                    if line.strip():
                        message = json.loads(line)
                        if isinstance(message, dict):
                            self._handle(message)
                    if self._result is not None:
                        return self._result
            elif self._process.poll() is not None:
                raise RuntimeError(f"The local Codex CLI exited before producing an image (code {self._process.returncode}).")
        except (OSError, ValueError, RuntimeError) as error:
            self._error = str(error)
            self.status = self._error
            raise RuntimeError(self._error) from None
        return None

    def close(self):
        """Interrupt any active turn, stop the child, and remove temporary files."""
        if self._closed:
            return
        self._closed = True
        process = self._process
        try:
            if process and process.poll() is None:
                if self._thread_id and self._turn_id:
                    try:
                        self._request("turn/interrupt", {"threadId": self._thread_id, "turnId": self._turn_id}, 7)
                    except RuntimeError:
                        pass
                try:
                    process.stdin.close()
                except OSError:
                    pass
                try:
                    process.wait(timeout=0.15)
                except subprocess.TimeoutExpired:
                    process.terminate()
                    process.wait(timeout=0.5)
            elif process and process.stdin:
                process.stdin.close()
        finally:
            if self._output:
                self._output.close()
            self._scratch.cleanup()
