"""JSON persistence with normalization and atomic replacement."""

from __future__ import annotations

import json
import os
from pathlib import Path
import tempfile
from typing import Any

from .models import NotepadData, QuickCommandData


def read_json(path: str | os.PathLike[str], default: Any = None) -> Any:
    try:
        with Path(path).open("r", encoding="utf-8-sig") as stream:
            return json.load(stream)
    except (OSError, UnicodeError, json.JSONDecodeError):
        return default


def write_json_atomic(path: str | os.PathLike[str], value: Any) -> None:
    target = Path(path)
    target.parent.mkdir(parents=True, exist_ok=True)
    payload = json.dumps(value, ensure_ascii=False, indent=2) + "\n"
    temporary_path: Path | None = None
    try:
        with tempfile.NamedTemporaryFile(
            mode="w",
            encoding="utf-8",
            newline="\n",
            prefix=f".{target.name}.",
            suffix=".tmp",
            dir=target.parent,
            delete=False,
        ) as stream:
            temporary_path = Path(stream.name)
            stream.write(payload)
            stream.flush()
            os.fsync(stream.fileno())
        os.replace(temporary_path, target)
    finally:
        if temporary_path is not None:
            temporary_path.unlink(missing_ok=True)


def load_notepad(path: str | os.PathLike[str]) -> NotepadData:
    return NotepadData.from_mapping(read_json(path, {}))


def save_notepad(path: str | os.PathLike[str], data: NotepadData) -> None:
    write_json_atomic(path, data.to_persisted_dict())


def load_quick_commands(path: str | os.PathLike[str]) -> QuickCommandData:
    return QuickCommandData.from_mapping(read_json(path, {}))


def save_quick_commands(path: str | os.PathLike[str], data: QuickCommandData) -> None:
    write_json_atomic(path, data.to_dict())
