"""Append-only window events consumed by host plugin adapters."""

from __future__ import annotations

from datetime import datetime
import json
from pathlib import Path
from typing import Any
from uuid import uuid4


def append_window_event(data_path: Path, event_type: str, payload: dict[str, Any]) -> None:
    event_path = Path(str(data_path) + ".events.jsonl")
    event_path.parent.mkdir(parents=True, exist_ok=True)
    event = {
        "id": uuid4().hex,
        "type": event_type,
        "time": datetime.now().astimezone().isoformat(timespec="milliseconds"),
        "payload": payload,
    }
    with event_path.open("a", encoding="utf-8", newline="\n") as stream:
        stream.write(json.dumps(event, ensure_ascii=False, separators=(",", ":")) + "\n")
