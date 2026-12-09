"""Qt Quick desktop window."""

from __future__ import annotations

import os
from pathlib import Path
import sys

from PySide6.QtCore import QTimer, QUrl
from PySide6.QtGui import QGuiApplication
from PySide6.QtQml import QQmlApplicationEngine

from .qml_model import TaskListModel
from .service import NotepadService


def run_gui(path: Path, session: str = "") -> int:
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
    engine = QQmlApplicationEngine()
    engine.rootContext().setContextProperty("dataFile", str(path))
    engine.load(QUrl.fromLocalFile(str(Path(__file__).with_name("qml") / "Main.qml")))
    if not engine.rootObjects():
        return 1
    window = engine.rootObjects()[0]
    window.setProperty("modelBridge", model)
    window.setProperty("windowTitle", service.read().title or "Conversation Notepad")
    pid_path = Path(str(path) + ".pid")
    pid_path.parent.mkdir(parents=True, exist_ok=True)
    pid_path.write_text(str(os.getpid()), encoding="ascii")
    refresh = QTimer()
    refresh.setInterval(500)
    refresh.timeout.connect(model.reload)
    refresh.start()

    def refresh_window_state() -> None:
        window.setProperty("windowTitle", model.title or "Conversation Notepad")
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

    app.aboutToQuit.connect(cleanup)
    try:
        return app.exec()
    finally:
        lock_file.close()
