# Native UI migration

## Decision

Move the desktop window from PowerShell-hosted WinForms to a compiled C# WinForms application. Keep the existing JSON data format and command semantics so the migration can be incremental.

This is the lowest-risk native option for the current Windows-only product:

- It removes the visible PowerShell host and temporary launcher scripts from the UI process.
- It preserves the existing WinForms layout and behavior with the smallest rewrite.
- A dedicated executable gives reliable process identity and shutdown behavior.
- It does not require Python, Node.js, Electron, WebView2, or a browser runtime.

## Runtime target

Use .NET Framework 4.8 for the first native release. It is broadly available on supported Windows 10 and Windows 11 systems and keeps the plugin package substantially smaller than a self-contained .NET 8 application.

Keep a .NET 8 self-contained build as a fallback distribution if field testing finds machines without a usable .NET Framework installation. That fallback trades a much larger package for a fully bundled runtime.

## Migration stages

### Stage 1: Native window

Add `ChatNotepad.exe` as a C# WinForms application. It reads and writes the existing `.codex/chat-notepad` JSON files, keeps the current session isolation rules, and owns the window lifecycle directly.

Temporarily retain `np.ps1` as the command adapter used by Codex. It continues to implement the current CLI surface, but launches `ChatNotepad.exe` instead of creating and running a temporary PowerShell GUI script.

### Stage 2: Native command adapter

Add `ChatNotepad.Cli.exe` or expose a command mode from `ChatNotepad.exe`. Port JSON locking, migration, and command dispatch from PowerShell while preserving command names and exit behavior.

Keep the PowerShell entry point as a small compatibility shim for one release so existing instructions and automations continue to work.

### Stage 3: Remove the PowerShell runtime path

Switch the skill instructions to the native command adapter. Retain only an optional installation or diagnostics script if needed. Remove temporary launcher generation and PowerShell PID tracking.

## Compatibility comparison

| Option | Target compatibility | Package size | Rewrite cost | Recommendation |
| --- | --- | ---: | ---: | --- |
| .NET Framework 4.8 WinForms | Strong on Windows 10/11 | Small | Low | Primary |
| .NET 8 WinForms, self-contained | Strong, runtime bundled | Large | Low to medium | Fallback |
| WPF | Strong on Windows | Small to large | Medium | No clear benefit for this UI |
| WebView2 | Depends on WebView2 Runtime | Medium | High | Avoid for first migration |
| Tauri | More build and runtime complexity | Medium | High | Avoid for first migration |
| Electron | Bundled but very large | Very large | High | Not suitable |
| Python/Tk | Python is not guaranteed | Medium to large | Medium | Not suitable |

## Release requirements

- Build on a Windows CI runner.
- Sign the executable when a code-signing certificate is available.
- Test Windows 10 and Windows 11 at 100%, 125%, 150%, and 200% display scaling.
- Verify paths containing spaces and non-ASCII characters.
- Preserve UTF-8 JSON compatibility and atomic writes.
- Verify upgrade from legacy `.workbuddy` data and current `.codex/chat-notepad` data.
- Ensure the UI process has no console subsystem window.
