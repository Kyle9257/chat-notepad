# Python and QML migration

The migration branch is `codex/python-qml-migration`. Python and Qt Quick replace the PowerShell-hosted window and command implementation in stages, keeping the existing JSON formats during transition.

## Architecture

- Python owns task and command state, persistence, session routing, and IPC.
- QML owns the window, layout, animation, input, and presentation.
- `src/chat_notepad/qml/Main.qml` owns window state and shared shortcuts; `WindowHeader.qml`, `TaskPage.qml`, `QuickCommandsPage.qml`, and `WindowChrome.qml` split the header, task view, quick-command view, and window chrome.
- `QAbstractListModel` exposes task rows to QML.
- The existing JSON formats remain the compatibility contract.
- The eventual Windows package will bundle a Python runtime and PySide6 so users do not need a system Python installation.

## Stage 1: data contract

- Added typed models for session data, tasks, quick commands, window records, and persisted UI state.
- Added tolerant JSON loading and same-directory atomic writes.
- Added compatibility coverage for current and legacy formats, normalization, Unicode, and atomic replacement.
- Compared model normalization with the PowerShell reader, including case-insensitive status and parent-ID behavior.

## Stage 2: Python CLI and Qt Quick shell

- Added a Python task service and CLI for opening and closing the window, listing nested tasks, setting title and goal, adding and removing tasks, changing task levels and statuses, editing notes, and clearing completed or all tasks.
- Added a PySide6 Essentials `QAbstractListModel` and a QML always-on-top window matching the prior two-page layout, with task progress, status and level controls, nested tasks, notes, quick commands, traffic-light chrome, resize grips, collapse, and zoom shortcuts.
- Added the `chat-notepad` console entry point and included QML and icon resources in the Python package.
- Ported CLI operations for subtasks, levels, quick-command CRUD/use, and tab switching. Quick-command use records counts and copies command text to the clipboard.
- Added compatibility for the legacy per-window `.pos` state file and the global quick-command JSON file.
- Kept JSON file formats unchanged so the PowerShell implementation and new Python implementation can share data.

## Remaining

- Package a standalone Windows runtime and define the Skill entry point switch. The Python GUI registers its window lifecycle, the CLI supports `windows` inventory and graceful `closeall` requests, task rows can be reordered by dragging, and quick-command paste targets an open Codex/ChatGPT desktop window. Top-level tasks move with their subtasks; subtasks reorder within their parent.
- Validate window lifecycle, saved geometry, common DPI scales, and bundled QML/icon loading before removing legacy scripts.
