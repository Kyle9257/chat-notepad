"""Best-effort paste into an open Codex or ChatGPT desktop window."""

from __future__ import annotations

import ctypes
import os
from pathlib import Path
import time

from PySide6.QtGui import QGuiApplication


def paste_into_chat(text: str) -> str:
    QGuiApplication.clipboard().setText(text)
    if os.name != "nt":
        return "CLIPBOARD_ONLY"

    user32 = ctypes.WinDLL("user32", use_last_error=True)
    kernel32 = ctypes.WinDLL("kernel32", use_last_error=True)
    handle = ctypes.c_void_p
    user32.IsWindowVisible.argtypes = [handle]
    user32.IsWindowVisible.restype = ctypes.c_bool
    user32.GetWindowThreadProcessId.argtypes = [handle, ctypes.POINTER(ctypes.c_ulong)]
    user32.GetWindowThreadProcessId.restype = ctypes.c_ulong
    user32.EnumWindows.argtypes = [ctypes.c_void_p, ctypes.c_void_p]
    user32.EnumWindows.restype = ctypes.c_bool
    user32.IsIconic.argtypes = [handle]
    user32.IsIconic.restype = ctypes.c_bool
    user32.ShowWindow.argtypes = [handle, ctypes.c_int]
    user32.SetForegroundWindow.argtypes = [handle]
    user32.SetForegroundWindow.restype = ctypes.c_bool
    user32.GetForegroundWindow.restype = handle
    user32.keybd_event.argtypes = [ctypes.c_ubyte, ctypes.c_ubyte, ctypes.c_ulong, ctypes.c_size_t]
    kernel32.OpenProcess.argtypes = [ctypes.c_ulong, ctypes.c_bool, ctypes.c_ulong]
    kernel32.OpenProcess.restype = handle
    kernel32.QueryFullProcessImageNameW.argtypes = [handle, ctypes.c_ulong, ctypes.c_wchar_p, ctypes.POINTER(ctypes.c_ulong)]
    kernel32.QueryFullProcessImageNameW.restype = ctypes.c_bool
    kernel32.CloseHandle.argtypes = [handle]
    kernel32.CloseHandle.restype = ctypes.c_bool
    enum_callback = ctypes.WINFUNCTYPE(ctypes.c_bool, ctypes.c_void_p, ctypes.c_void_p)
    matches: list[int] = []

    def visit(hwnd: int, _context: int) -> bool:
        if not user32.IsWindowVisible(hwnd):
            return True
        pid = ctypes.c_ulong()
        user32.GetWindowThreadProcessId(hwnd, ctypes.byref(pid))
        process = kernel32.OpenProcess(0x1000, False, pid.value)
        if not process:
            return True
        try:
            size = ctypes.c_ulong(1024)
            buffer = ctypes.create_unicode_buffer(size.value)
            if kernel32.QueryFullProcessImageNameW(process, 0, buffer, ctypes.byref(size)):
                name = Path(buffer.value).stem.casefold()
                if name in {"chatgpt", "codex", "openai.codex", "workbuddy-app"}:
                    matches.append(int(hwnd))
        finally:
            kernel32.CloseHandle(process)
        return True

    user32.EnumWindows(enum_callback(visit), 0)
    if not matches:
        return "NO_WINDOW"

    hwnd = matches[0]
    if user32.IsIconic(hwnd):
        user32.ShowWindow(hwnd, 9)
    user32.SetForegroundWindow(hwnd)
    foreground = user32.GetForegroundWindow()
    if (foreground.value if foreground else 0) != hwnd:
        return "FOCUS_FAILED"
    time.sleep(0.12)

    user32.keybd_event(0x11, 0, 0, 0)
    user32.keybd_event(0x56, 0, 0, 0)
    user32.keybd_event(0x56, 0, 2, 0)
    user32.keybd_event(0x11, 0, 2, 0)
    return "PASTED_KEYS"
