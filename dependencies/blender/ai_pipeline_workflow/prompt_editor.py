"""Store each node's multiline prompt in its own Blender Text datablock."""

import bpy


_editor_key = None


def prompt_value(node):
    text = node.prompt_text
    return text.as_string() if text is not None else node.prompt


def _new_prompt(node, value):
    text = bpy.data.texts.new(f"AI Prompt • {node.name}")
    text.from_string(value)
    text.cursor_set(0)
    node.prompt_text = text
    return text


def ensure_prompt(node):
    if node.prompt_text is not None:
        return node.prompt_text
    return _new_prompt(node, node.prompt)


def copy_prompt(node, source):
    if source.prompt_text is not None:
        _new_prompt(node, source.prompt_text.as_string())


def _find_editor(windows):
    if _editor_key is None:
        return None, None

    window_id, screen_id, area_id = _editor_key
    for window in windows:
        if window.as_pointer() != window_id:
            continue
        screen = window.screen
        if screen.as_pointer() == screen_id and len(screen.areas) == 1:
            area = screen.areas[0]
            if area.as_pointer() == area_id and area.type == "TEXT_EDITOR":
                return window, area
        break
    return None, None


def _new_editor(context, windows):
    existing = {window.as_pointer() for window in windows}
    with context.temp_override(window=context.window):
        if "FINISHED" not in bpy.ops.wm.window_new():
            raise RuntimeError("Blender could not open the prompt editor window.")

    window = next((window for window in windows if window.as_pointer() not in existing), None)
    if window is None or len(window.screen.areas) != 1:
        raise RuntimeError("Blender could not initialize the prompt editor window.")
    area = window.screen.areas[0]
    area.type = "TEXT_EDITOR"
    return window, area


def _show_text(area, text):
    space = area.spaces.active
    space.use_live_edit = False
    space.show_word_wrap = True
    space.show_syntax_highlight = False
    space.text = text
    area.tag_redraw()


def show_prompt(context, node):
    """Edit a node's prompt without replacing the graph or another editor."""
    global _editor_key
    if bpy.app.background or context.window is None or context.window_manager is None:
        raise RuntimeError("Open the prompt editor from an interactive Blender window.")

    windows = context.window_manager.windows
    window, area = _find_editor(windows)
    if window is None:
        window, area = _new_editor(context, windows)
        _editor_key = window.as_pointer(), window.screen.as_pointer(), area.as_pointer()
    _show_text(area, ensure_prompt(node))
    return window


def close_prompt_tracking():
    """Forget runtime window state before file load or add-on disabling."""
    global _editor_key
    _editor_key = None
