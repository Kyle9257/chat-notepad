"""Task operations shared by the CLI and desktop application."""

from __future__ import annotations

from datetime import datetime
import hashlib
import os
from pathlib import Path
import re
import secrets
import subprocess
import sys
import time
from typing import Any, Iterable, Mapping

from .models import BindingContext, ConversationContext, NotepadData, RuntimeContext, Task
from .storage import load_notepad, save_notepad


def session_data_path(workspace: Path, session: str) -> Path:
    root = workspace / ".codex" / "chat-notepad"
    if session:
        short = hashlib.sha256(session.encode("utf-8")).hexdigest()[:8]
        return root / "sessions" / f"{short}.json"
    return root / "notepad.json"


def window_registry_dir() -> Path:
    return Path.home() / ".codex" / "chat-notepad" / "windows"


def register_window(path: Path, session: str, title: str, pid: int) -> Path:
    from .models import WindowRecord
    from .storage import write_json_atomic

    short = path.stem
    record_path = window_registry_dir() / f"{short}.json"
    record = WindowRecord(
        session=session, short=short, data=str(path.resolve()), pid=pid,
        title=title, ts=datetime.now().astimezone().isoformat(timespec="seconds"),
    )
    write_json_atomic(record_path, record.to_dict())
    return record_path


def list_window_records() -> list[dict[str, object]]:
    from .storage import read_json

    directory = window_registry_dir()
    records = []
    if not directory.exists():
        return records
    for record_path in directory.glob("*.json"):
        try:
            record = read_json(record_path, {})
            pid = int(record.get("pid", 0))
            data = Path(str(record.get("data", "")))
            pid_path = Path(str(data) + ".pid")
            running = (
                pid > 0
                and pid_path.exists()
                and pid_path.read_text(encoding="ascii").strip() == str(pid)
                and _window_lock_held(Path(str(data) + ".lock"))
            )
            if running:
                records.append(record)
            else:
                record_path.unlink(missing_ok=True)
        except (OSError, ValueError, AttributeError):
            record_path.unlink(missing_ok=True)
    return sorted(records, key=lambda item: str(item.get("ts", "")))


def _window_lock_held(lock_path: Path) -> bool:
    if not lock_path.exists():
        return False
    with lock_path.open("a+b") as lock_file:
        lock_file.seek(0)
        try:
            if os.name == "nt":
                import msvcrt
                msvcrt.locking(lock_file.fileno(), msvcrt.LK_NBLCK, 1)
                msvcrt.locking(lock_file.fileno(), msvcrt.LK_UNLCK, 1)
            else:
                import fcntl
                fcntl.flock(lock_file.fileno(), fcntl.LOCK_EX | fcntl.LOCK_NB)
                fcntl.flock(lock_file.fileno(), fcntl.LOCK_UN)
            return False
        except (OSError, BlockingIOError):
            return True


def close_all_windows() -> int:
    records = list_window_records()
    for record in records:
        data = str(record.get("data", ""))
        if data:
            try:
                Path(data + ".close").write_text("close", encoding="ascii")
            except OSError:
                pass
    return len(records)


class NotepadService:
    def __init__(self, path: Path, session: str = "") -> None:
        self.path = path
        self.session = session

    def read(self) -> NotepadData:
        data = load_notepad(self.path)
        if self.session:
            data.session = self.session
        return data

    def update(self, data: NotepadData) -> None:
        if self.session:
            data.session = self.session
        save_notepad(self.path, data)

    def add(self, text: str, level: int | None = None) -> Task:
        match = re.match(r"^([!！]{1,3})\s*(.+)$", text.strip())
        parsed_level = min(4, len(match.group(1)) + 1) if match else 1
        if level is not None and not 1 <= level <= 4:
            raise ValueError("level must be 1-4")
        task_level = level if level is not None else parsed_level
        body = match.group(2).strip() if match else re.sub(r"^[-*]\s*", "", text.strip()).strip()
        if not body:
            raise ValueError("missing task text")
        data = self.read()
        status = "todo" if any(item.status == "doing" for item in data.steps) else "doing"
        task = Task(secrets.token_hex(3), body, status, "", task_level)
        data.steps.append(task)
        self.update(data)
        return task

    def add_many(self, lines: Iterable[str]) -> int:
        count = 0
        for line in lines:
            if line.strip():
                self.add(line)
                count += 1
        return count

    def resolve(self, key: str, data: NotepadData | None = None) -> Task:
        data = data or self.read()
        match = next((task for task in data.steps if task.id.casefold() == key.casefold()), None)
        if match:
            return match
        top = [task for task in data.steps if not task.parent]
        try:
            index = int(key) - 1
        except ValueError:
            index = -1
        if 0 <= index < len(top):
            return top[index]
        raise KeyError(key)

    def set_status(self, key: str, status: str) -> Task:
        data = self.read()
        task = self.resolve(key, data)
        if status == "doing":
            for other in data.steps:
                if other.status == "doing" and other.id != task.id:
                    other.status = "todo"
        task.status = status
        self.update(data)
        return task

    def set_title(self, title: str) -> None:
        data = self.read()
        data.title = title
        self.update(data)

    def update_context(self, payload: Mapping[str, Any]) -> NotepadData:
        data = self.read()
        if "binding" in payload:
            data.binding = BindingContext.from_mapping(payload.get("binding"))
        if "conversation" in payload:
            incoming = ConversationContext.from_mapping(payload.get("conversation"))
            if incoming.title:
                data.conversation.title = incoming.title
            if incoming.current_request:
                data.conversation.current_request = incoming.current_request
            if incoming.last_turn_id:
                data.conversation.last_turn_id = incoming.last_turn_id
        if "runtime" in payload:
            data.runtime = RuntimeContext.from_mapping(payload.get("runtime"))
        self.update(data)
        return data

    def remove(self, key: str) -> Task:
        data = self.read()
        task = self.resolve(key, data)
        remove_ids = {task.id}
        if not task.parent:
            remove_ids.update(item.id for item in data.steps if item.parent == task.id)
        data.steps = [item for item in data.steps if item.id not in remove_ids]
        self.update(data)
        return task

    def clear_done(self) -> int:
        data = self.read()
        done_ids = {task.id for task in data.steps if task.status == "done"}
        original = len(done_ids)
        data.steps = [task for task in data.steps if task.id not in done_ids]
        for task in data.steps:
            if task.parent in done_ids:
                task.parent = ""
        self.update(data)
        return original

    def set_level(self, key: str, level: int) -> Task:
        if not 1 <= level <= 4:
            raise ValueError("level must be 1-4")
        data = self.read()
        task = self.resolve(key, data)
        task.level = level
        self.update(data)
        return task

    def add_subtasks(
        self,
        parent_key: str,
        lines: Iterable[str],
        level: int | None = None,
    ) -> list[Task]:
        if level is not None and not 1 <= level <= 4:
            raise ValueError("level must be 1-4")
        data = self.read()
        parent = self.resolve(parent_key, data)
        if parent.parent:
            raise ValueError("parent must be a top-level task")
        parent_index = data.steps.index(parent)
        insert_at = parent_index + 1
        while insert_at < len(data.steps) and data.steps[insert_at].parent == parent.id:
            insert_at += 1
        has_doing = any(item.status == "doing" for item in data.steps)
        new_tasks: list[Task] = []
        for line in lines:
            match = re.match(r"^([!！]{1,3})\s*(.+)$", line.strip())
            task_level = (
                level
                if level is not None
                else min(4, len(match.group(1)) + 1) if match else min(4, parent.level)
            )
            body = match.group(2).strip() if match else re.sub(r"^[-*]\s*", "", line.strip()).strip()
            if not body:
                continue
            new_tasks.append(Task(secrets.token_hex(3), body, "todo" if has_doing else "doing", parent.id, task_level))
            has_doing = True
        data.steps[insert_at:insert_at] = new_tasks
        self.update(data)
        return new_tasks

    def request_close(self) -> bool:
        lock_path = Path(str(self.path) + ".lock")
        lock_path.parent.mkdir(parents=True, exist_ok=True)
        with lock_path.open("a+b") as lock_file:
            lock_file.seek(0)
            try:
                if os.name == "nt":
                    import msvcrt
                    msvcrt.locking(lock_file.fileno(), msvcrt.LK_NBLCK, 1)
                    msvcrt.locking(lock_file.fileno(), msvcrt.LK_UNLCK, 1)
                else:
                    import fcntl
                    fcntl.flock(lock_file.fileno(), fcntl.LOCK_EX | fcntl.LOCK_NB)
                    fcntl.flock(lock_file.fileno(), fcntl.LOCK_UN)
                return False
            except (OSError, BlockingIOError):
                Path(str(self.path) + ".close").write_text("close", encoding="ascii")
                return True

    def clear(self) -> None:
        data = self.read()
        data.goal, data.steps, data.notes = "", [], ""
        self.update(data)

    def launch(self, title: str = "") -> tuple[int, bool] | None:
        pid_path = Path(str(self.path) + ".pid")
        lock_path = Path(str(self.path) + ".lock")
        gate_path = Path(str(self.path) + ".launch-lock")
        lock_path.parent.mkdir(parents=True, exist_ok=True)
        with gate_path.open("a+b") as gate_file:
            gate_file.seek(0)
            gate_file.write(b"0")
            gate_file.flush()
            gate_file.seek(0)
            if os.name == "nt":
                import msvcrt
                msvcrt.locking(gate_file.fileno(), msvcrt.LK_LOCK, 1)
            else:
                import fcntl
                fcntl.flock(gate_file.fileno(), fcntl.LOCK_EX)
            try:
                with lock_path.open("a+b") as lock_file:
                    lock_file.seek(0)
                    try:
                        if os.name == "nt":
                            import msvcrt
                            msvcrt.locking(lock_file.fileno(), msvcrt.LK_NBLCK, 1)
                            msvcrt.locking(lock_file.fileno(), msvcrt.LK_UNLCK, 1)
                        else:
                            import fcntl
                            fcntl.flock(lock_file.fileno(), fcntl.LOCK_EX | fcntl.LOCK_NB)
                            fcntl.flock(lock_file.fileno(), fcntl.LOCK_UN)
                        is_running = False
                    except (OSError, BlockingIOError):
                        is_running = True
                if is_running:
                    try:
                        return int(pid_path.read_text(encoding="ascii").strip()), True
                    except (OSError, ValueError):
                        return 0, True

                pid_path.unlink(missing_ok=True)
                # 重新开窗不清空已有计划：崩溃后重开、或用户关窗再开，都不该把清单抹掉。
                # 新会话本来就没有数据文件，读到的是空默认值，这里不需要再重置一次。
                data = self.read()
                if title:
                    data.title = title
                self.update(data)
                Path(str(self.path) + ".close").unlink(missing_ok=True)
                flags = getattr(subprocess, "CREATE_NO_WINDOW", 0)
                env = os.environ.copy()
                if self.session:
                    env["CODEX_THREAD_ID"] = self.session
                gui_executable = sys.executable
                if getattr(sys, "frozen", False):
                    gui_command = [gui_executable, "gui", "--data", str(self.path), "--session", self.session]
                else:
                    if os.name == "nt" and gui_executable.lower().endswith("python.exe"):
                        pythonw = str(Path(gui_executable).with_name("pythonw.exe"))
                        if Path(pythonw).exists():
                            gui_executable = pythonw
                    gui_command = [
                        gui_executable, "-m", "chat_notepad", "gui",
                        "--data", str(self.path), "--session", self.session,
                    ]
                proc = subprocess.Popen(
                    gui_command,
                    cwd=Path.cwd(),
                    stdin=subprocess.DEVNULL,
                    stdout=subprocess.DEVNULL,
                    stderr=subprocess.DEVNULL,
                    creationflags=flags,
                    env=env,
                )
                deadline = time.monotonic() + 4
                while time.monotonic() < deadline:
                    try:
                        return int(pid_path.read_text(encoding="ascii").strip()), False
                    except (OSError, ValueError):
                        if proc.poll() is not None:
                            return None
                        time.sleep(0.05)
                return proc.pid, False
            finally:
                if os.name == "nt":
                    import msvcrt
                    gate_file.seek(0)
                    msvcrt.locking(gate_file.fileno(), msvcrt.LK_UNLCK, 1)
                else:
                    import fcntl
                    fcntl.flock(gate_file.fileno(), fcntl.LOCK_UN)
