"""Command line entry point for the desktop plugin."""

from __future__ import annotations

import argparse
from datetime import datetime
import json
import os
from pathlib import Path
import secrets
import sys

from .models import QuickCommand
from .service import NotepadService, close_all_windows, list_window_records, session_data_path
from .storage import load_quick_commands, save_quick_commands


def _tolerate_unencodable_output() -> None:
    """Keep interactive consoles readable and piped output machine-decodable.

    A Windows console should keep its own code page, but the moment stdout is a pipe
    (an editor, a test, the DSH plugin reading the task list) the bytes must be UTF-8:
    otherwise a Chinese Windows writes GBK and every reader decoding UTF-8 gets 乱码.
    In both cases an unencodable character is replaced rather than raising.
    """
    for stream in (sys.stdout, sys.stderr):
        try:
            if stream.isatty():
                stream.reconfigure(errors="replace")
            else:
                stream.reconfigure(encoding="utf-8", errors="replace")
        except (AttributeError, ValueError, OSError):
            pass


def main() -> int:
    _tolerate_unencodable_output()
    parser = argparse.ArgumentParser(prog="chat-notepad")
    parser.add_argument("action", nargs="?", default="open")
    parser.add_argument("arg", nargs="*")
    parser.add_argument("--data", type=Path)
    parser.add_argument("--session", default=os.getenv("CODEX_THREAD_ID") or os.getenv("CODEX_SESSION_ID", ""))
    parser.add_argument("--title", default="")
    parser.add_argument("--context-json", default="")
    parser.add_argument("--json", action="store_true")
    args = parser.parse_args()
    path = args.data or session_data_path(Path.cwd(), args.session)
    service = NotepadService(path, args.session)
    quick_path = Path.home() / ".codex" / "chat-notepad" / "quickcommands.json"
    action = args.action.lower()
    value = " ".join(args.arg)
    try:
        if action == "gui":
            from .app import run_gui
            return run_gui(path, args.session)
        if action == "open":
            result = service.launch(args.title)
            if result is None:
                print("OPEN_TRIGGERED")
            else:
                pid, already_running = result
                state = "ALREADY_RUNNING" if already_running else "OPENED"
                print(f"{state} pid={pid}" if pid else "OPEN_TRIGGERED")
        elif action == "list":
            data = service.read()
            done = sum(task.status == "done" for task in data.steps)
            if args.json:
                result = data.to_dict()
                result["progress"] = f"{done}/{len(data.steps)}"
                print(json.dumps(result, ensure_ascii=False, indent=2))
            else:
                print(f"GOAL: {data.goal or '(未设定)'}")
                top_tasks = [task for task in data.steps if not task.parent]
                for index, task in enumerate(top_tasks, 1):
                    mark = {"done": "[x]", "doing": "[>]", "todo": "[ ]"}[task.status]
                    print(f"{mark} {index}. {task.text} (id:{task.id})")
                    for child_index, child in enumerate((item for item in data.steps if item.parent == task.id), 1):
                        child_mark = {"done": "[x]", "doing": "[>]", "todo": "[ ]"}[child.status]
                        print(f"    {child_mark} {child_index}- {child.text} (id:{child.id})")
                print(f"PROGRESS: {done}/{len(data.steps)}")
                if data.notes.strip():
                    print(f"NOTES: {data.notes.strip()}")
                print(f"SESSION: {data.session}")
                print(f"TITLE: {data.title or '(未设定)'}")
                print(f"DATA: {path}")
        elif action == "goal":
            data = service.read(); data.goal = value; service.update(data)
            print(f"GOAL_SET: {data.goal}")
        elif action in {"note", "notes"}:
            data = service.read()
            data.notes = data.notes.rstrip() + "\n" + value[1:].strip() if value.startswith("+") else value
            service.update(data); print("NOTES_UPDATED")
        elif action == "context":
            if not args.context_json:
                raise ValueError("context requires --context-json")
            payload = json.loads(args.context_json)
            if not isinstance(payload, dict):
                raise ValueError("context payload must be an object")
            data = service.update_context(payload)
            print(f"CONTEXT_UPDATED: {data.binding.status} {data.runtime.status}")
        elif action == "add":
            task = service.add(value); print(f"ADDED id={task.id} level={task.level} status={task.status} : {task.text}")
        elif action == "addmany":
            count = service.add_many("\n".join(args.arg).splitlines()); print(f"ADDED_MANY total={count}")
        elif action in {"sub", "submany"}:
            if len(args.arg) < 2:
                raise ValueError(f"usage: {action} <parent-id|number> <text>")
            tasks = service.add_subtasks(args.arg[0], " ".join(args.arg[1:]).splitlines())
            if action == "sub":
                if not tasks:
                    raise ValueError("empty text")
                print(f"ADDED_SUB id={tasks[0].id} status={tasks[0].status} : {tasks[0].text}")
            else:
                print(f"ADDED_MANY_SUB added={len(tasks)} ids={','.join(task.id for task in tasks)}")
        elif action == "level":
            if len(args.arg) != 2:
                raise ValueError("usage: level <id|number> <1-3>")
            task = service.set_level(args.arg[0], int(args.arg[1]))
            print(f"LEVEL_SET: L{task.level} : {task.text}")
        elif action == "title":
            service.set_title(value)
            print(f"TITLE_SET: {value}")
        elif action == "tab":
            if value not in {"quick", "plan"}:
                raise ValueError("usage: tab <quick|plan>")
            Path(str(path) + ".tab").write_text(value, encoding="ascii")
            print(f"TAB_SET: {value}")
        elif action in {"do", "done", "todo"}:
            task = service.set_status(value, {"do": "doing", "done": "done", "todo": "todo"}[action])
            print(f"{action.upper()}: {task.text}")
        elif action == "rm":
            task = service.remove(value)
            print(f"REMOVED: {task.text}")
        elif action == "clear-done":
            print(f"CLEARED_DONE: {service.clear_done()}")
        elif action == "clear":
            service.clear(); print("CLEARED")
        elif action == "close":
            if service.request_close():
                print("CLOSE_REQUESTED")
            else:
                print("WINDOW_NOT_RUNNING")
        elif action == "windows":
            records = list_window_records()
            if not records:
                print("NO_WINDOWS")
            for record in records:
                data_path = Path(str(record.get("data", "")))
                data = NotepadService(data_path).read()
                done = sum(task.status == "done" for task in data.steps)
                mark = "*" if args.session and record.get("session") == args.session else " "
                print(f"{mark}#{record.get('short', '')}  {record.get('title', '')}  pid={record.get('pid', 0)}  {done}/{len(data.steps)}  {data_path}")
            print(f"TOTAL={len(records)}")
        elif action == "closeall":
            print(f"CLOSED_ALL={close_all_windows()}")
        elif action == "qcmd-list":
            commands = load_quick_commands(quick_path).items
            for index, item in enumerate(commands, 1):
                preview = " ".join(item.text.splitlines())
                if len(preview) > 90:
                    preview = preview[:90] + "…"
                print(f"{index}. [{item.label}] {preview} (id:{item.id}, uses:{item.uses})")
        elif action == "qcmd-add":
            if not value.strip():
                raise ValueError("usage: qcmd-add <label|command>")
            parts = value.split("|", 1)
            if len(parts) == 2:
                label, command_text = parts[0].strip(), parts[1].strip()
            else:
                command_text = value.strip()
                label = command_text.splitlines()[0][:18]
            if not command_text:
                raise ValueError("command text is empty")
            commands = load_quick_commands(quick_path)
            item = QuickCommand(secrets.token_hex(3), label or command_text.splitlines()[0][:18], command_text)
            commands.items.append(item)
            save_quick_commands(quick_path, commands)
            print(f"QCMD_ADDED id={item.id} label={item.label}")
        elif action in {"qcmd-use", "qcmd", "qcmd-paste"}:
            if not value:
                raise ValueError(f"usage: {action} <id|number>")
            commands = load_quick_commands(quick_path)
            item = next((entry for entry in commands.items if entry.id.casefold() == value.casefold()), None)
            if item is None:
                try:
                    index = int(value) - 1
                except ValueError:
                    index = -1
                if 0 <= index < len(commands.items):
                    item = commands.items[index]
            if item is None:
                raise KeyError(value)
            item.uses += 1
            item.last_used = datetime.now().astimezone().isoformat(timespec="seconds")
            commands.items.sort(key=lambda entry: -entry.uses)
            save_quick_commands(quick_path, commands)
            if action == "qcmd-paste":
                from PySide6.QtGui import QGuiApplication
                from .paste import paste_into_chat
                clipboard_app = QGuiApplication.instance() or QGuiApplication([])
                print(f"PASTE_STATE={paste_into_chat(item.text)}")
            else:
                print(item.text)
        elif action == "qcmd-rm":
            if not value:
                raise ValueError("usage: qcmd-rm <id|number>")
            commands = load_quick_commands(quick_path)
            item = next((entry for entry in commands.items if entry.id.casefold() == value.casefold()), None)
            if item is None:
                try:
                    index = int(value) - 1
                except ValueError:
                    index = -1
                if 0 <= index < len(commands.items):
                    item = commands.items[index]
            if item is None:
                raise KeyError(value)
            commands.items.remove(item)
            save_quick_commands(quick_path, commands)
            print(f"QCMD_REMOVED: {item.label}")
        else:
            print(f"ERROR: unsupported command: {action}", file=sys.stderr)
            return 2
    except (json.JSONDecodeError, KeyError, ValueError) as error:
        print(f"ERROR: {error}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
