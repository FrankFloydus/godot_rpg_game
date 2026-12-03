"""Show a generated map in a dedicated native Blender Image Editor."""

import bpy


_viewer_key = None
_shown_image = None


def _find_viewer(window_manager=None):
    global _viewer_key, _shown_image
    if _viewer_key is None:
        return None, None

    window_manager = window_manager or bpy.context.window_manager
    if window_manager is not None:
        window_id, screen_id, area_id = _viewer_key
        for window in window_manager.windows:
            if window.as_pointer() != window_id:
                continue
            screen = window.screen
            if screen.as_pointer() != screen_id or len(screen.areas) != 1:
                break
            area = screen.areas[0]
            if area.as_pointer() == area_id and area.type == "IMAGE_EDITOR":
                return window, area
            break

    _viewer_key = None
    _shown_image = None
    return None, None


def viewer_image(window_manager=None):
    """Return the image currently displayed in the add-on's detached window."""
    _, area = _find_viewer(window_manager)
    return area.spaces.active.image if area is not None else None


def _fit_image(window, area):
    region = next((region for region in area.regions if region.type == "WINDOW"), None)
    if region is None or region.width <= 1 or region.height <= 1:
        return False
    with bpy.context.temp_override(window=window, area=area, region=region):
        if bpy.ops.image.view_all.poll():
            return "FINISHED" in bpy.ops.image.view_all(fit_view=True)
    return False


def _fit_after_layout():
    window, area = _find_viewer()
    if area is not None:
        image = area.spaces.active.image
        if image is not None and image.session_uid == _shown_image:
            _fit_image(window, area)
    return None


def _set_image(window, area, image, fit=False):
    global _shown_image
    had_extra_user = image is not None and image.use_extra_user
    area.spaces.active.image = image
    if image is not None and not had_extra_user:
        # Blender promotes a displayed image to an extra user. The add-on owns
        # the generated map and must be able to discard it after detaching it.
        image.use_extra_user = False
    _shown_image = image.session_uid if image is not None else None
    area.tag_redraw()
    if fit and not _fit_image(window, area):
        if not bpy.app.timers.is_registered(_fit_after_layout):
            bpy.app.timers.register(_fit_after_layout, first_interval=0.1)


def show_map(context, image):
    """Open or reuse a detached viewer. The original workspace is untouched."""
    global _viewer_key
    if image is None:
        raise RuntimeError("Generate a preview before opening the map viewer.")
    if bpy.app.background or context.window is None or context.window_manager is None:
        raise RuntimeError("Open the map viewer from a Blender window.")

    window_manager = context.window_manager
    window, area = _find_viewer(window_manager)
    if window is None:
        existing_windows = {window.as_pointer() for window in window_manager.windows}
        # This native operator creates a large, centered, single-editor window.
        with context.temp_override(window=context.window):
            if "FINISHED" not in bpy.ops.wm.window_new():
                raise RuntimeError("Blender could not open the map viewer window.")
        window = next(
            (window for window in window_manager.windows if window.as_pointer() not in existing_windows),
            None,
        )
        if window is None or len(window.screen.areas) != 1:
            raise RuntimeError("Blender could not initialize the map viewer editor.")
        area = window.screen.areas[0]
        with context.temp_override(window=window, area=area):
            area.type = "IMAGE_EDITOR"
            area.spaces.active.mode = "VIEW"
        _viewer_key = window.as_pointer(), window.screen.as_pointer(), area.as_pointer()

    if area.spaces.active.image != image:
        _set_image(window, area, image, fit=True)
    return window


def replace_preview_images(old_images, new_images):
    """Keep the displayed map and zoom when a same-size preview is regenerated."""
    window, area = _find_viewer()
    if area is None:
        return
    displayed = area.spaces.active.image
    for role, old_image in old_images.items():
        if displayed is None or displayed != old_image:
            continue
        image = new_images.get(role)
        if image != displayed:
            fit = image is not None and tuple(displayed.size) != tuple(image.size)
            _set_image(window, area, image, fit=fit)
        break


def release_preview_images(images):
    """Detach a displayed image slated for disposal, leaving the viewer ready to reuse."""
    window, area = _find_viewer()
    if area is not None:
        displayed = area.spaces.active.image
        if displayed is not None and displayed in images:
            _set_image(window, area, None)


def reset():
    """Detach the add-on's map and forget its window before unregister or file load."""
    global _viewer_key, _shown_image
    if bpy.app.timers.is_registered(_fit_after_layout):
        bpy.app.timers.unregister(_fit_after_layout)
    window, area = _find_viewer()
    if area is not None:
        displayed = area.spaces.active.image
        if displayed is not None and displayed.session_uid == _shown_image:
            _set_image(window, area, None)
    _viewer_key = None
    _shown_image = None
