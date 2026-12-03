"""Substance 3D Painter companion for the RPG Diffuse Maps bridge."""

from dataclasses import dataclass
from importlib import reload
import logging
from pathlib import Path

from PySide6 import QtCore, QtWidgets
from substance_painter import colormanagement, export, layerstack, project, resource, textureset, ui
from substance_painter.exception import ProjectError, ResourceNotFoundError, ServiceNotFoundError

from . import rpg_painter_protocol as protocol


_LOG = logging.getLogger(__name__)
_CONTEXT = "godot_rpg_game.painter_bridge"
_BASE_LAYER = "Blender Base"
_EXPORT_PRESET = "RPG Diffuse Maps"
_CHANNELS = (
    ("base_color", textureset.ChannelType.BaseColor, textureset.ChannelFormat.RGB8),
    ("normal", textureset.ChannelType.Normal, textureset.ChannelFormat.RGB16),
    ("roughness", textureset.ChannelType.Roughness, textureset.ChannelFormat.L8),
    ("metallic", textureset.ChannelType.Metallic, textureset.ChannelFormat.L8),
    ("ao", textureset.ChannelType.AO, textureset.ChannelFormat.L8),
)
_EXPORT_SOURCES = {
    "base_color": ("documentMap", "baseColor", "RGB"),
    "normal": ("virtualMap", "Normal_OpenGL", "RGB"),
    "roughness": ("documentMap", "roughness", "L"),
    "metallic": ("documentMap", "metallic", "L"),
    "ao": ("documentMap", "ambientOcclusion", "L"),
}


@dataclass
class _Handoff:
    ticket: Path
    manifest_path: Path
    manifest: dict
    project_path: Path
    mesh: Path
    maps: dict
    create: bool
    phase: str = "open"

    @classmethod
    def from_ticket(cls, ticket):
        request = protocol.read_request(ticket)
        manifest_path = Path(request["manifest"])
        manifest = protocol.read_manifest(manifest_path)
        if request["job_id"] != manifest["job_id"]:
            raise ValueError("Blender ticket and asset manifest have different job IDs.")
        resolution = manifest["resolution"]
        if resolution & (resolution - 1):
            raise ValueError("Painter requires a power-of-two resolution for this texture set.")
        project_path = protocol.resolve_file(manifest_path, manifest["project"])
        mesh = protocol.resolve_file(manifest_path, manifest["mesh"])
        maps = {role: protocol.resolve_file(manifest_path, manifest["maps"][role]) for role, _, _ in _CHANNELS}
        for path in (mesh, *maps.values()):
            if not path.is_file():
                raise FileNotFoundError(f"Blender handoff file is missing: {path.name}")
        return cls(ticket, manifest_path, manifest, project_path, mesh, maps, not project_path.exists())


def _project_path():
    value = project.file_path() if project.is_open() else None
    # A new project created from a template can report the .spt path before Save As.
    if value and Path(value).suffix.lower() == ".spp":
        return Path(value).resolve()
    return None


def _texture_stack(material):
    sets = textureset.all_texture_sets()
    if len(sets) != 1:
        raise ValueError(f"This Blender atlas requires one Painter Texture Set. Painter imported {len(sets)}.")
    texture_set = sets[0]
    stacks = texture_set.all_stacks()
    if len(stacks) != 1 or stacks[0].name():
        raise ValueError(f"Texture Set {texture_set.name()} needs the standard single layer stack.")
    if texture_set.name() != material:
        _LOG.info("Painter named Blender material %r as %r.", material, texture_set.name())
    return texture_set, stacks[0]


def _base_layer(stack, create):
    roots = layerstack.get_root_layer_nodes(stack)
    matches = [node for node in roots if node.get_name() == _BASE_LAYER]
    if len(matches) == 1 and isinstance(matches[0], layerstack.FillLayerNode):
        if create:
            raise ValueError("The Painter template already contains a layer named Blender Base.")
        return matches[0]
    if matches or not create:
        raise ValueError("Keep exactly one Blender Base fill layer at the root of the Painter stack.")
    if roots:
        position = layerstack.InsertPosition.below_node(roots[-1])
    else:
        position = layerstack.InsertPosition.from_textureset_stack(stack)
    fill = layerstack.insert_fill(position)
    fill.set_name(_BASE_LAYER)
    fill.set_projection_mode(layerstack.ProjectionMode.UV)
    return fill


def _set_resource_color_space(source, role):
    candidates = {
        "base_color": (colormanagement.GenericColorSpace.sRGB,),
        "normal": (colormanagement.NormalColorSpace.NormalXYZRight, colormanagement.GenericColorSpace.Raw),
    }.get(role, (colormanagement.DataColorSpace.Data, colormanagement.GenericColorSpace.Raw))
    available = source.list_available_color_spaces()
    for color_space in candidates:
        if color_space in available:
            source.set_color_space(color_space)
            return
    # Some configurations expose a fixed transform for a data channel.
    if role == "base_color":
        _LOG.warning("Painter assigned its default color transform to Blender Base Color.")


def _fill_from_handoff(handoff):
    manifest = handoff.manifest
    metadata = project.Metadata(_CONTEXT)
    if not handoff.create:
        signature = metadata.get("mesh_signature")
        if signature != manifest["mesh_signature"]:
            if signature is None:
                raise ValueError("This Painter project was not created by the Blender bridge.")
            raise ValueError("Mesh or UV layout changed. Send to a new Painter project to preserve existing paint.")
        if metadata.get("manifest") == handoff.manifest_path.name:
            return

    texture_set, stack = _texture_stack(manifest["material"])
    if not handoff.create:
        _base_layer(stack, create=False)

    resources = {
        role: resource.import_project_resource(
            str(handoff.maps[role]), resource.Usage.TEXTURE,
            name=f"Blender {role} {manifest['job_id']}"
        ).identifier()
        for role, _, _ in _CHANNELS
    }
    for _, channel, pixel_format in _CHANNELS:
        if not stack.has_channel(channel):
            stack.add_channel(channel, pixel_format)
    fill = _base_layer(stack, create=handoff.create)
    fill.active_channels = {channel for _, channel, _ in _CHANNELS}
    for role, channel, _ in _CHANNELS:
        source = fill.set_source(channel, resources[role])
        _set_resource_color_space(source, role)
    if not handoff.create:
        resolution = manifest["resolution"]
        current = texture_set.get_resolution()
        if (current.width, current.height) != (resolution, resolution):
            texture_set.set_resolution(textureset.Resolution(resolution, resolution))

    metadata.set("mesh_signature", manifest["mesh_signature"])
    metadata.set("manifest", handoff.manifest_path.name)


def _export_config(directory, texture_set_name, resolution):
    maps = []
    for role, (map_type, map_name, channels) in _EXPORT_SOURCES.items():
        maps.append({
            "fileName": role,
            "channels": [
                {"destChannel": channel, "srcChannel": channel,
                 "srcMapType": map_type, "srcMapName": map_name}
                for channel in channels
            ],
        })
    return {
        "exportPath": str(directory),
        "exportShaderParams": False,
        "defaultExportPreset": _EXPORT_PRESET,
        "exportPresets": [{"name": _EXPORT_PRESET, "maps": maps}],
        "exportList": [{"rootPath": texture_set_name}],
        "exportParameters": [{"parameters": {
            "fileFormat": "png",
            "bitDepth": "8",
            "dithering": False,
            "paddingAlgorithm": "infinite",
            "sizeLog2": [resolution.bit_length() - 1] * 2,
        }}],
    }


def _return_maps():
    if not project.is_open() or project.is_busy() or not project.is_in_edition_state():
        raise RuntimeError("Open the Blender bridge project and wait for Painter to finish processing.")
    current = _project_path()
    metadata = project.Metadata(_CONTEXT)
    manifest_name = metadata.get("manifest")
    if current is None or not manifest_name or Path(manifest_name).name != manifest_name:
        raise RuntimeError("Open a saved Painter project created by Send to Substance Painter.")
    manifest_path = current.parent / manifest_name
    manifest = protocol.read_manifest(manifest_path)
    if (protocol.resolve_file(manifest_path, manifest["project"]) != current
            or metadata.get("mesh_signature") != manifest["mesh_signature"]):
        raise ValueError("This Painter project no longer matches its Blender asset manifest.")

    texture_set, _ = _texture_stack(manifest["material"])
    directory = (manifest_path.parent / "returns" / protocol.new_job()).resolve()
    directory.mkdir(parents=True)
    config = _export_config(directory, texture_set.name(), manifest["resolution"])
    result = export.export_project_textures(config)
    if result.status not in (export.ExportStatus.Success, export.ExportStatus.Warning):
        raise RuntimeError(result.message or "Painter did not finish exporting maps.")
    if result.status == export.ExportStatus.Warning:
        _LOG.warning("Painter completed the map export with warnings: %s", result.message)

    outputs = {}
    for paths in result.textures.values():
        for value in paths:
            candidate = Path(value)
            if not candidate.is_absolute():
                candidate = directory / candidate
            path = candidate.resolve()
            if path.parent != directory or path.suffix.lower() != ".png" or not path.is_file():
                raise ValueError(f"Painter returned an unexpected map path: {candidate.name}")
            if path.stem not in _EXPORT_SOURCES or path.stem in outputs:
                raise ValueError(f"Painter returned an unexpected map name: {path.name}")
            outputs[path.stem] = path

    missing = _EXPORT_SOURCES.keys() - outputs.keys()
    if missing:
        raise RuntimeError(f"Painter did not export {', '.join(sorted(missing))}.")
    protocol.write_return(manifest_path, outputs)
    return directory


class _Bridge:
    def __init__(self):
        self.menu = QtWidgets.QMenu("RPG Diffuse Maps")
        self.menu.setObjectName("rpg-diffuse-maps-bridge")
        self.menu.addAction("Send Maps to Blender", self.send_back)
        self.menu.addAction("Process Blender Requests", self.tick)
        ui.add_menu(self.menu)

        self.waiting = set()
        self.active = None
        self.processing = False
        self.timer = QtCore.QTimer(self.menu)
        self.timer.setInterval(750)
        self.timer.timeout.connect(self.tick)
        self.timer.start()

    def close(self):
        self.timer.stop()
        if self.active is not None:
            try:
                protocol.write_status(self.active.ticket, "waiting",
                                      "Enable the Painter bridge to continue the transfer.")
            except OSError:
                _LOG.exception("Could not update the pending Blender handoff.")
        self.active = None
        ui.delete_ui_element(self.menu)

    def send_back(self):
        if self.processing or self.active is not None:
            QtWidgets.QMessageBox.information(self.menu, _EXPORT_PRESET, "Wait for the incoming Blender handoff.")
            return
        self.processing = True
        try:
            directory = _return_maps()
        except (ValueError, KeyError, OSError, RuntimeError, ProjectError, ResourceNotFoundError) as error:
            _LOG.exception("Could not send maps to Blender.")
            QtWidgets.QMessageBox.warning(self.menu, _EXPORT_PRESET, str(error))
        else:
            QtWidgets.QMessageBox.information(self.menu, _EXPORT_PRESET,
                                              f"Maps are ready in Blender.\n\n{directory}")
        finally:
            self.processing = False

    def tick(self):
        if self.processing:
            return
        self.processing = True
        try:
            if self.active is None:
                self._accept_request()
            if self.active is not None:
                self._advance()
        except ServiceNotFoundError:
            # At application startup the plugin may load before Painter's project service.
            return
        except (ValueError, KeyError, OSError, RuntimeError, ProjectError, ResourceNotFoundError) as error:
            handoff, self.active = self.active, None
            if handoff:
                try:
                    protocol.write_status(handoff.ticket, "error", str(error))
                except OSError:
                    _LOG.exception("Could not report the failed Blender handoff.")
            _LOG.exception("Could not complete the incoming Blender handoff.")
        finally:
            self.processing = False

    def _accept_request(self):
        tickets = protocol.pending_requests()
        self.waiting.intersection_update(tickets)
        for ticket in tickets:
            try:
                handoff = _Handoff.from_ticket(ticket)
            except (ValueError, KeyError, OSError) as error:
                protocol.write_status(ticket, "error", str(error))
                continue

            if project.is_open():
                if project.is_busy() or not project.is_in_edition_state():
                    return
                if project.needs_saving():
                    if ticket not in self.waiting:
                        protocol.write_status(ticket, "waiting",
                                              "Save your open Painter project to receive the Blender handoff.")
                        self.waiting.add(ticket)
                    continue

            protocol.write_status(ticket, "working", "Preparing the Painter project.")
            self.waiting.discard(ticket)
            self.active = handoff
            return

    def _advance(self):
        handoff = self.active
        if handoff.phase == "open":
            if project.is_open():
                if project.is_busy() or not project.is_in_edition_state():
                    return
                current = _project_path()
                if current != handoff.project_path:
                    if project.needs_saving():
                        protocol.write_status(handoff.ticket, "waiting",
                                              "Save your open Painter project to receive the Blender handoff.")
                        self.active = None
                    else:
                        project.close()
                    return
            elif handoff.create:
                settings = project.Settings(
                    normal_map_format=project.NormalMapFormat.OpenGL,
                    tangent_space_mode=project.TangentSpace.PerFragment,
                    project_workflow=project.ProjectWorkflow.Default,
                    default_texture_resolution=handoff.manifest["resolution"],
                    import_cameras=False,
                )
                options = {"settings": settings}
                sdk_root = Path(project.__file__).resolve().parents[3]
                template = sdk_root / "starter_assets" / "templates" / "Blender.spt"
                if template.is_file():
                    options["template_file_path"] = str(template)
                project.create(str(handoff.mesh), **options)
            else:
                project.open(str(handoff.project_path))
            handoff.phase = "layers"
            return

        if not project.is_open() or project.is_busy() or not project.is_in_edition_state():
            return
        expected = None if handoff.create else handoff.project_path
        if _project_path() != expected:
            raise RuntimeError("Another Painter project became active during the Blender handoff.")
        if handoff.create and Path(project.last_imported_mesh_path()).resolve() != handoff.mesh:
            raise RuntimeError("The open Painter mesh differs from the Blender handoff.")
        if handoff.phase == "layers":
            _fill_from_handoff(handoff)
            handoff.phase = "save"
            if not project.is_busy():
                self._advance()
        elif handoff.phase == "save":
            if handoff.create:
                if handoff.project_path.exists():
                    raise FileExistsError("Another Painter project now occupies the intended .spp path.")
                project.save_as(str(handoff.project_path))
            elif project.needs_saving():
                project.save()
            protocol.write_status(handoff.ticket, "ready", f"Painter project ready: {handoff.project_path.name}")
            self.active = None


_bridge = None


def start_plugin():
    global _bridge
    if _bridge is None:
        _bridge = _Bridge()


def close_plugin():
    global _bridge
    if _bridge is not None:
        _bridge.close()
        _bridge = None


def reload_plugin():
    reload(protocol)
