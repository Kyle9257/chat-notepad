# Python and QML migration

The migration branch is `codex/python-qml-migration`. The existing PowerShell Plugin remains the behavior reference while Python components are introduced in small, compatibility-tested stages.

## Architecture direction

- Python owns task and command state, persistence, session routing, and IPC.
- QML owns the window, layout, animation, input, and presentation state.
- `QAbstractListModel` exposes task and quick-command rows to QML.
- The existing JSON formats remain the persistence contract during the first migration stages.
- The eventual packaged application will provide GUI and CLI modes from a bundled runtime, with a local socket connecting CLI requests to a running GUI.

## Progress

### Stage 1: data contract

- Added typed models for session data, tasks, quick commands, window records, and persisted UI state.
- Added tolerant JSON loading and same-directory atomic writes.
- Added stdlib `unittest` coverage for current and legacy formats, normalization, Unicode, and atomic replacement.
- Compared model normalization with the PowerShell reader, including case-insensitive status and parent-ID behavior.

### Next

Build the Python command service around these models and compare its output and mutations against the current `np.ps1` command contract. Keep QML and runtime packaging out of this stage so data compatibility remains independently verifiable.
