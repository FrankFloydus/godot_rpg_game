"""Activate the RPG Painter Bridge once Painter starts handling Qt events."""

import importlib
import logging

from PySide6 import QtCore
import substance_painter_plugins


_LOG = logging.getLogger(__name__)
_timer = None


def _start_companion():
    close_plugin()
    if QtCore.QCoreApplication.closingDown():
        return
    try:
        companion = importlib.import_module("rpg_painter_bridge")
        if not substance_painter_plugins.is_plugin_started(companion):
            substance_painter_plugins.start_plugin(companion)
    except Exception:
        _LOG.exception("Could not start RPG Painter Bridge.")


def start_plugin():
    global _timer
    app = QtCore.QCoreApplication.instance()
    if app is None or _timer is not None or QtCore.QCoreApplication.closingDown():
        return
    _timer = QtCore.QTimer(app)
    _timer.setSingleShot(True)
    _timer.timeout.connect(_start_companion)
    _timer.start(0)


def close_plugin():
    global _timer
    timer, _timer = _timer, None
    if timer is not None and not QtCore.QCoreApplication.closingDown():
        timer.stop()
        timer.deleteLater()
