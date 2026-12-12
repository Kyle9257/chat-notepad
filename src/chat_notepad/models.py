"""Typed models for the JSON formats used by the PowerShell implementation."""

from __future__ import annotations

from dataclasses import dataclass, field
from datetime import datetime
import secrets
from typing import Any, Mapping


_TASK_STATUSES = {"todo", "doing", "done"}


def _text(value: Any) -> str:
    return "" if value is None else str(value)


def _new_id(used: set[str]) -> str:
    while True:
        candidate = secrets.token_hex(3)
        if candidate not in used:
            return candidate


def _integer(value: Any, default: int = 0) -> int:
    try:
        if isinstance(value, bool):
            return int(value)
        return int(value)
    except (TypeError, ValueError, OverflowError):
        return default


@dataclass(slots=True)
class Task:
    id: str
    text: str
    status: str = "todo"
    parent: str = ""
    level: int = 1

    @classmethod
    def from_mapping(cls, value: Mapping[str, Any]) -> Task | None:
        text = _text(value.get("text"))
        if not text.strip():
            return None

        status = _text(value.get("status")).lower()
        if status not in _TASK_STATUSES:
            status = "todo"

        level = min(4, max(1, _integer(value.get("level"), 1)))
        return cls(
            id=_text(value.get("id")),
            text=text,
            status=status,
            parent=_text(value.get("parent")).strip(),
            level=level,
        )

    def to_dict(self) -> dict[str, Any]:
        return {
            "id": self.id,
            "text": self.text,
            "status": self.status,
            "parent": self.parent,
            "level": self.level,
        }


@dataclass(slots=True)
class BindingContext:
    host: str = ""
    conversation_id: str = ""
    agent_id: str = ""
    workspace: str = ""
    status: str = "unbound"

    @classmethod
    def from_mapping(cls, value: Any) -> BindingContext:
        source = value if isinstance(value, Mapping) else {}
        return cls(
            host=_text(source.get("host")),
            conversation_id=_text(source.get("conversationId")),
            agent_id=_text(source.get("agentId")),
            workspace=_text(source.get("workspace")),
            status=_text(source.get("status")) or "unbound",
        )

    def to_dict(self) -> dict[str, Any]:
        return {
            "host": self.host,
            "conversationId": self.conversation_id,
            "agentId": self.agent_id,
            "workspace": self.workspace,
            "status": self.status,
        }


@dataclass(slots=True)
class ConversationContext:
    title: str = ""
    current_request: str = ""
    last_turn_id: str = ""

    @classmethod
    def from_mapping(cls, value: Any) -> ConversationContext:
        source = value if isinstance(value, Mapping) else {}
        return cls(
            title=_text(source.get("title")),
            current_request=_text(source.get("currentRequest")),
            last_turn_id=_text(source.get("lastTurnId")),
        )

    def to_dict(self) -> dict[str, Any]:
        return {
            "title": self.title,
            "currentRequest": self.current_request,
            "lastTurnId": self.last_turn_id,
        }


@dataclass(slots=True)
class RuntimeContext:
    status: str = "idle"
    activity: str = ""
    tool: str = ""
    updated: str = ""

    @classmethod
    def from_mapping(cls, value: Any) -> RuntimeContext:
        source = value if isinstance(value, Mapping) else {}
        return cls(
            status=_text(source.get("status")) or "idle",
            activity=_text(source.get("activity")),
            tool=_text(source.get("tool")),
            updated=_text(source.get("updated")),
        )

    def to_dict(self) -> dict[str, Any]:
        return {
            "status": self.status,
            "activity": self.activity,
            "tool": self.tool,
            "updated": self.updated,
        }


@dataclass(slots=True)
class NotepadData:
    session: str = ""
    title: str = ""
    goal: str = ""
    steps: list[Task] = field(default_factory=list)
    notes: str = ""
    binding: BindingContext = field(default_factory=BindingContext)
    conversation: ConversationContext = field(default_factory=ConversationContext)
    runtime: RuntimeContext = field(default_factory=RuntimeContext)

    @classmethod
    def from_mapping(cls, value: Any) -> NotepadData:
        if not isinstance(value, Mapping):
            return cls()

        tasks: list[Task] = []
        used_ids: set[str] = set()
        top_ids: set[str] = set()
        raw_steps = value.get("steps", [])
        if not isinstance(raw_steps, list):
            raw_steps = []

        for raw in raw_steps:
            if not isinstance(raw, Mapping):
                continue
            task = Task.from_mapping(raw)
            if task is None:
                continue

            raw_id = task.id
            if not task.id or task.id.casefold() in used_ids:
                task.id = _new_id(used_ids)
            used_ids.add(task.id.casefold())

            # Match the existing reader: parents must point to an earlier top-level
            # task. Invalid references are flattened to the top level.
            if task.parent and (
                task.parent.casefold() == raw_id.casefold()
                or task.parent.casefold() not in top_ids
            ):
                task.parent = ""
            tasks.append(task)
            if not task.parent:
                top_ids.add(task.id.casefold())

        return cls(
            session=_text(value.get("session")),
            title=_text(value.get("title")),
            goal=_text(value.get("goal")),
            steps=tasks,
            notes=_text(value.get("notes")),
            binding=BindingContext.from_mapping(value.get("binding")),
            conversation=ConversationContext.from_mapping(value.get("conversation")),
            runtime=RuntimeContext.from_mapping(value.get("runtime")),
        )

    def to_dict(self, *, updated: str | None = None) -> dict[str, Any]:
        result: dict[str, Any] = {
            "session": self.session,
            "title": self.title,
            "goal": self.goal,
            "steps": [task.to_dict() for task in self.steps],
            "notes": self.notes,
        }
        if self.binding != BindingContext():
            result["binding"] = self.binding.to_dict()
        if self.conversation != ConversationContext():
            result["conversation"] = self.conversation.to_dict()
        if self.runtime != RuntimeContext():
            result["runtime"] = self.runtime.to_dict()
        if updated is not None:
            result["updated"] = updated
        return result

    def to_persisted_dict(self) -> dict[str, Any]:
        return self.to_dict(updated=datetime.now().astimezone().strftime("%Y-%m-%dT%H:%M:%S"))


@dataclass(slots=True)
class QuickCommand:
    id: str
    label: str
    text: str
    uses: int = 0
    last_used: str = ""

    @classmethod
    def from_mapping(cls, value: Mapping[str, Any]) -> QuickCommand | None:
        text = _text(value.get("text"))
        if not text.strip():
            return None
        label = _text(value.get("label"))
        if not label.strip():
            label = text
        return cls(
            id=_text(value.get("id")),
            label=label,
            text=text,
            uses=_integer(value.get("uses"), 0),
            last_used=_text(value.get("lastUsed")),
        )

    def to_dict(self) -> dict[str, Any]:
        return {
            "id": self.id,
            "label": self.label,
            "text": self.text,
            "uses": self.uses,
            "lastUsed": self.last_used,
        }


@dataclass(slots=True)
class QuickCommandData:
    version: int = 1
    items: list[QuickCommand] = field(default_factory=list)

    @classmethod
    def from_mapping(cls, value: Any) -> QuickCommandData:
        if not isinstance(value, Mapping):
            return cls()
        raw_items = value.get("items", [])
        if not isinstance(raw_items, list):
            raw_items = []
        items: list[QuickCommand] = []
        for raw in raw_items:
            if not isinstance(raw, Mapping):
                continue
            item = QuickCommand.from_mapping(raw)
            if item is None:
                continue
            if not item.id:
                item.id = _new_id(set())
            items.append(item)
        return cls(version=_integer(value.get("version"), 1), items=items)

    def to_dict(self) -> dict[str, Any]:
        return {"version": 1, "items": [item.to_dict() for item in self.items]}


@dataclass(slots=True)
class WindowRecord:
    session: str
    short: str
    data: str
    pid: int
    title: str
    ts: str

    @classmethod
    def from_mapping(cls, value: Mapping[str, Any]) -> WindowRecord:
        return cls(
            session=_text(value.get("session")),
            short=_text(value.get("short")),
            data=_text(value.get("data")),
            pid=max(0, _integer(value.get("pid"), 0)),
            title=_text(value.get("title")),
            ts=_text(value.get("ts")),
        )

    def to_dict(self) -> dict[str, Any]:
        return {
            "session": self.session,
            "short": self.short,
            "data": self.data,
            "pid": self.pid,
            "title": self.title,
            "ts": self.ts,
        }


@dataclass(slots=True)
class UiState:
    x: int = 0
    y: int = 0
    width: int = 0
    height: int = 0
    collapsed: bool = False
    zoom: float = 1.2

    @classmethod
    def parse(cls, value: str) -> UiState:
        parts = value.split(",")
        if len(parts) == 2:
            parts.extend(["0", "0", "0", "1.2"])
        if len(parts) != 6:
            return cls()
        try:
            zoom = float(parts[5])
        except ValueError:
            zoom = 1.2
        if not 0.8 <= zoom <= 1.8:
            zoom = 1.2
        return cls(
            x=_integer(parts[0]),
            y=_integer(parts[1]),
            width=max(0, _integer(parts[2])),
            height=max(0, _integer(parts[3])),
            collapsed=parts[4].strip() == "1",
            zoom=zoom,
        )

    def serialize(self) -> str:
        zoom = format(self.zoom, "g")
        return f"{self.x},{self.y},{self.width},{self.height},{1 if self.collapsed else 0},{zoom}"
