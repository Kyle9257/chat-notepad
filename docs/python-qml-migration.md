# Python and QML migration

The migration branch is `codex/python-qml-migration`. Python and Qt Quick replace the PowerShell-hosted window and command implementation in stages, keeping the existing JSON formats during transition.

## Architecture

- Python owns task and command state, persistence, session routing, and IPC.
- QML owns the window, layout, animation, input, and presentation.
- `src/chat_notepad/qml/Main.qml` owns window state and shared shortcuts; `WindowHeader.qml`, `TaskPage.qml`, `QuickCommandsPage.qml`, and `WindowChrome.qml` split the header, task view, quick-command view, and window chrome.
- `QAbstractListModel` exposes task rows to QML.
- The existing JSON formats remain the compatibility contract.
- The Windows onedir package bundles the Python runtime and PySide6 so users do not need a system Python installation.

## Stage 1: data contract

- Added typed models for session data, tasks, quick commands, window records, and persisted UI state.
- Added tolerant JSON loading and same-directory atomic writes.
- Added compatibility coverage for current and legacy formats, normalization, Unicode, and atomic replacement.
- Compared model normalization with the PowerShell reader, including case-insensitive status and parent-ID behavior.

## Stage 2: Python CLI and Qt Quick shell

- Added a Python task service and CLI for opening and closing the window, listing nested tasks, setting title and goal, adding and removing tasks, changing task levels and statuses, editing notes, and clearing completed or all tasks.
- Added a PySide6 Essentials `QAbstractListModel` and a QML always-on-top window matching the prior two-page layout, with task progress, status and level presentation, nested-task display, notes, quick commands, traffic-light chrome, resize grips, collapse, and zoom shortcuts. The desktop UI adds top-level tasks; nested-task creation and level changes are available through the CLI. Task rows use click/double-click and drag interactions; the right-click menu has been removed.
- Added the `chat-notepad` console entry point and included QML and icon resources in the Python package.
- Ported CLI operations for subtasks, levels, quick-command CRUD/use, and tab switching. `qcmd-use` records usage and prints command text; `qcmd-paste` and the desktop quick-command action attempt to paste into an open Codex/ChatGPT window, retaining the text on the clipboard as a fallback.
- Added compatibility for the legacy per-window `.pos` state file and the global quick-command JSON file.
- Kept JSON file formats unchanged so the PowerShell implementation and new Python implementation can share data.

## Stage 3: Windows portable package

- Added a versioned PyInstaller onedir build, portable ZIP, per-user installer, and stable command launcher. Installs live under `%LOCALAPPDATA%\ChatNotepad\versions`; upgrades retain prior versions and do not move task data.
- The ZIP was checked for archive integrity and required files. In an isolated temporary user directory, installation, active-version update, previous-version retention, CLI argument forwarding, packaged GUI startup/window registration, and clean shutdown all passed.
- QML startup was also checked at scale factors 1.0, 1.25, 1.5, and 2.0. These checks confirm startup, not visual layout quality.

## Remaining

- Visually inspect the packaged window on a real desktop, especially layout and clipping at common Windows DPI settings.
- Review third-party license notices before publishing a release.
