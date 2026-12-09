"""Qt Quick desktop window."""

from __future__ import annotations

import os
from pathlib import Path
import sys

from PySide6.QtCore import QTimer, QUrl
from PySide6.QtGui import QGuiApplication, QWindow
from PySide6.QtQml import QQmlApplicationEngine, QQmlComponent

from .qml_model import QuickCommandListModel, TaskListModel
from .models import UiState
from .service import NotepadService, register_window


def run_gui(path: Path, session: str = "") -> int:
    # The native Windows style does not allow QML controls to customize their backgrounds.
    os.environ.setdefault("QT_QUICK_CONTROLS_STYLE", "Basic")
    app = QGuiApplication(sys.argv[:1])
    app.setApplicationName("Conversation Notepad")
    service = NotepadService(path, session)
    path.parent.mkdir(parents=True, exist_ok=True)
    lock_path = Path(str(path) + ".lock")
    lock_file = lock_path.open("a+b")
    lock_file.seek(0)
    lock_file.write(b"0")
    lock_file.flush()
    lock_file.seek(0)
    if os.name == "nt":
        import msvcrt
        msvcrt.locking(lock_file.fileno(), msvcrt.LK_NBLCK, 1)
    else:
        import fcntl
        fcntl.flock(lock_file.fileno(), fcntl.LOCK_EX | fcntl.LOCK_NB)

    model = TaskListModel(service)
    quick_commands = QuickCommandListModel(Path.home() / ".codex" / "chat-notepad" / "quickcommands.json")
    state_path = Path(str(path) + ".pos")
    try:
        saved_state = UiState.parse(state_path.read_text(encoding="utf-8")) if state_path.exists() else UiState()
    except OSError:
        saved_state = UiState()
    restored_width = saved_state.width
    restored_height = saved_state.height
    restore_position = state_path.exists() and 0 < restored_width <= 1200 and 0 < restored_height <= 1400
    if restored_width <= 0 or restored_width <= 485 or restored_width > 1200:
        restored_width = 576
    if restored_height <= 0 or restored_height <= 685 or restored_height > 1400:
        restored_height = 816
    window_properties = {
        "modelBridge": model,
        "quickCommands": quick_commands,
        "windowTitle": service.read().title or "对话记事本",
        "sessionTag": path.stem[:4],
        "width": restored_width,
        "height": restored_height,
        "expandedHeight": restored_height,
        "fontZoom": max(0.8, min(1.8, saved_state.zoom / 1.2 * 1.15)),
        "collapsed": False,
    }
    if restore_position:
        window_properties["x"] = saved_state.x
        window_properties["y"] = saved_state.y
    engine = QQmlApplicationEngine()
    component = QQmlComponent(engine, QUrl.fromLocalFile(str(Path(__file__).with_name("qml") / "Main.qml")))
    window = component.createWithInitialProperties(window_properties)
    if window is None:
        for error in component.errors():
            print(error.toString(), file=sys.stderr)
        return 1
    pid_path = Path(str(path) + ".pid")
    pid_path.parent.mkdir(parents=True, exist_ok=True)
    pid_path.write_text(str(os.getpid()), encoding="ascii")
    registry_path = register_window(path, session, str(window.property("windowTitle")), os.getpid())
    refresh = QTimer()
    refresh.setInterval(500)
    refresh.timeout.connect(model.reload)
    refresh.start()
    quick_refresh = QTimer()
    quick_refresh.setInterval(600)
    quick_refresh.timeout.connect(lambda: None if quick_commands.is_editing else quick_commands.reload())
    quick_refresh.start()
    previous_ui_state = ""

    def save_ui_state() -> None:
        nonlocal previous_ui_state
        try:
            if window.visibility() == QWindow.Visibility.Maximized:
                return
            saved_height = window.property("expandedHeight") if window.property("collapsed") else window.property("height")
            zoom = float(window.property("fontZoom")) * 1.2
            payload = (
                f"{int(window.property('x'))},{int(window.property('y'))},"
                f"{int(window.property('width'))},{int(saved_height)},"
                f"{1 if window.property('collapsed') else 0},{zoom:.2f}"
            )
            if payload != previous_ui_state:
                state_path.write_text(payload, encoding="ascii")
                previous_ui_state = payload
        except (OSError, TypeError, ValueError):
            pass

    ui_save = QTimer()
    ui_save.setInterval(700)
    ui_save.timeout.connect(save_ui_state)
    ui_save.start()

    def refresh_window_state() -> None:
        window.setProperty("windowTitle", model.title or "Conversation Notepad")
        tab_flag = Path(str(path) + ".tab")
        if tab_flag.exists():
            try:
                requested_tab = tab_flag.read_text(encoding="ascii").strip()
                if requested_tab in {"quick", "plan"}:
                    window.setProperty("activeTab", 1 if requested_tab == "quick" else 0)
            finally:
                tab_flag.unlink(missing_ok=True)
        close_flag = Path(str(path) + ".close")
        if close_flag.exists():
            close_flag.unlink(missing_ok=True)
            app.quit()

    model.fieldsChanged.connect(refresh_window_state)
    close_poll = QTimer()
    close_poll.setInterval(200)
    close_poll.timeout.connect(refresh_window_state)
    close_poll.start()

    def cleanup() -> None:
        try:
            if pid_path.read_text(encoding="ascii").strip() == str(os.getpid()):
                pid_path.unlink(missing_ok=True)
        except OSError:
            pass
        registry_path.unlink(missing_ok=True)

    app.aboutToQuit.connect(cleanup)
    app.aboutToQuit.connect(save_ui_state)
    try:
        return app.exec()
    finally:
        lock_file.close()
