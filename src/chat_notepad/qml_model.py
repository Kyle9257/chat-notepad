"""Qt list model bridging persisted tasks to Qt Quick."""

from __future__ import annotations

from pathlib import Path
import secrets
from datetime import datetime

from PySide6.QtCore import QAbstractListModel, QModelIndex, Property, Qt, Slot, Signal
from PySide6.QtGui import QGuiApplication

from .models import QuickCommand, Task
from .event_bus import append_window_event
from .service import NotepadService
from .storage import load_quick_commands, save_quick_commands


class TaskListModel(QAbstractListModel):
    IdRole = int(Qt.ItemDataRole.UserRole) + 1
    TextRole = IdRole + 1
    StatusRole = IdRole + 2
    LevelRole = IdRole + 3
    ParentRole = IdRole + 4

    changed = Signal()
    fieldsChanged = Signal()

    def __init__(self, service: NotepadService) -> None:
        super().__init__()
        self.service = service
        self._notepad = service.read()
        self.tasks = self._notepad.steps

    @Property(int, notify=changed)
    def count(self) -> int:
        return len(self.tasks)

    @Property(int, notify=changed)
    def completed(self) -> int:
        return sum(task.status == "done" for task in self.tasks)

    @Slot(int, result=str)
    def statusAt(self, row: int) -> str:
        return self.tasks[row].status if 0 <= row < len(self.tasks) else "todo"

    @Slot(int, result=int)
    def levelAt(self, row: int) -> int:
        return self.tasks[row].level if 0 <= row < len(self.tasks) else 1

    @Property(str, notify=fieldsChanged)
    def goal(self) -> str:
        return self._notepad.goal

    @Property(str, notify=fieldsChanged)
    def notes(self) -> str:
        return self._notepad.notes

    @Property(str, notify=fieldsChanged)
    def title(self) -> str:
        return self._notepad.title

    @Property(str, notify=fieldsChanged)
    def bindingLabel(self) -> str:
        binding = self._notepad.binding
        if binding.status != "bound":
            return "未绑定当前对话"
        agent = binding.agent_id[:8] if binding.agent_id else "Agent"
        return f"{binding.host or 'Agent'} · {agent}"

    @Property(str, notify=fieldsChanged)
    def workspaceLabel(self) -> str:
        workspace = self._notepad.binding.workspace.rstrip("/\\")
        return Path(workspace).name if workspace else ""

    @Property(str, notify=fieldsChanged)
    def runtimeStatus(self) -> str:
        return self._notepad.runtime.status

    @Property(str, notify=fieldsChanged)
    def currentActivity(self) -> str:
        return self._notepad.runtime.activity or self._notepad.conversation.current_request

    def roleNames(self) -> dict[int, bytes]:
        return {
            self.IdRole: b"taskId",
            self.TextRole: b"text",
            self.StatusRole: b"status",
            self.LevelRole: b"level",
            self.ParentRole: b"parentId",
        }

    def rowCount(self, parent: QModelIndex = QModelIndex()) -> int:
        return 0 if parent.isValid() else len(self.tasks)

    def data(self, index: QModelIndex, role: int = int(Qt.ItemDataRole.DisplayRole)):
        if not index.isValid() or not 0 <= index.row() < len(self.tasks):
            return None
        task = self.tasks[index.row()]
        return {
            self.IdRole: task.id,
            self.TextRole: task.text,
            self.StatusRole: task.status,
            self.LevelRole: task.level,
            self.ParentRole: task.parent,
        }.get(role)

    def reload(self) -> None:
        current = self.service.read()
        if current == self._notepad:
            return
        self.beginResetModel()
        self._notepad = current
        self.tasks = self._notepad.steps
        self.endResetModel()
        self.changed.emit()
        self.fieldsChanged.emit()

    @Slot(str)
    def setGoal(self, value: str) -> None:
        self._notepad = self.service.read()
        self._notepad.goal = value
        self.service.update(self._notepad)
        self._notepad = self.service.read()
        self.fieldsChanged.emit()
        append_window_event(self.service.path, "goal.changed", {"goal": value})

    @Slot(str)
    def setNotes(self, value: str) -> None:
        self._notepad = self.service.read()
        self._notepad.notes = value
        self.service.update(self._notepad)
        self._notepad = self.service.read()
        self.fieldsChanged.emit()
        append_window_event(self.service.path, "notes.changed", {"notes": value})

    @Slot(str, str)
    def setTaskText(self, task_id: str, text: str) -> None:
        data = self.service.read()
        task = self.service.resolve(task_id, data)
        if text.strip():
            task.text = text.strip()
        else:
            ids = {task.id}
            if not task.parent:
                ids.update(item.id for item in data.steps if item.parent == task.id)
            data.steps = [item for item in data.steps if item.id not in ids]
        self.service.update(data)
        self.reload()
        append_window_event(self.service.path, "task.text.changed", {"taskId": task_id, "text": text.strip()})

    @Slot(str)
    def cycleStatus(self, task_id: str) -> None:
        task = next((item for item in self.tasks if item.id == task_id), None)
        if task is None:
            return
        following = {"todo": "doing", "doing": "done", "done": "todo"}[task.status]
        self.service.set_status(task_id, following)
        self.reload()
        append_window_event(self.service.path, "task.status.changed", {"taskId": task_id, "status": following})

    @Slot(str, str)
    def setStatus(self, task_id: str, status: str) -> None:
        if status not in {"todo", "doing", "done"}:
            return

        previous = self._notepad
        self.service.set_status(task_id, status)
        current = self.service.read()
        if current == previous:
            return
        if [task.id for task in current.steps] != [task.id for task in previous.steps]:
            self.reload()
            return

        self._notepad = current
        self.tasks = current.steps
        for row, (old_task, task) in enumerate(zip(previous.steps, self.tasks)):
            roles = []
            if old_task.text != task.text:
                roles.append(self.TextRole)
            if old_task.status != task.status:
                roles.append(self.StatusRole)
            if old_task.level != task.level:
                roles.append(self.LevelRole)
            if old_task.parent != task.parent:
                roles.append(self.ParentRole)
            if roles:
                index = self.index(row, 0)
                self.dataChanged.emit(index, index, roles)

        self.changed.emit()
        self.fieldsChanged.emit()
        append_window_event(self.service.path, "task.status.changed", {"taskId": task_id, "status": status})

    @Slot(str, int)
    def setLevel(self, task_id: str, level: int) -> None:
        self.service.set_level(task_id, level)
        self.reload()
        append_window_event(self.service.path, "task.level.changed", {"taskId": task_id, "level": level})

    @Slot(str, str, int)
    def addSubtask(self, parent_id: str, text: str, level: int) -> None:
        if text.strip():
            tasks = self.service.add_subtasks(parent_id, [text], level)
            self.reload()
            for task in tasks:
                append_window_event(self.service.path, "task.added", {"taskId": task.id, "parentId": parent_id})

    @Slot(str)
    def removeTask(self, task_id: str) -> None:
        data = self.service.read()
        data.steps = [task for task in data.steps if task.id != task_id and task.parent != task_id]
        self.service.update(data)
        self.reload()
        append_window_event(self.service.path, "task.removed", {"taskId": task_id})

    @Slot(str, str)
    def moveTask(self, task_id: str, before_id: str) -> None:
        if task_id == before_id:
            return
        data = self.service.read()
        source = next((task for task in data.steps if task.id == task_id), None)
        target = next((task for task in data.steps if task.id == before_id), None)
        if source is None or target is None or source.parent != target.parent:
            return

        if source.parent:
            data.steps.remove(source)
            data.steps.insert(data.steps.index(target), source)
        else:
            groups: list[list[Task]] = []
            for task in data.steps:
                if not task.parent:
                    groups.append([task])
                else:
                    parent_group = next((group for group in groups if group[0].id == task.parent), None)
                    if parent_group is not None:
                        parent_group.append(task)
            source_group = next((group for group in groups if group[0].id == source.id), None)
            target_group = next((group for group in groups if group[0].id == target.id), None)
            if source_group is None or target_group is None:
                return
            groups.remove(source_group)
            groups.insert(groups.index(target_group), source_group)
            data.steps = [task for group in groups for task in group]

        self.service.update(data)
        self.reload()

    def _move_task_to_sibling_index(self, task_id: str, destination: int) -> bool:
        data = self.service.read()
        source = next((task for task in data.steps if task.id == task_id), None)
        if source is None:
            return False
        siblings = [task for task in data.steps if task.parent == source.parent]
        current = next((index for index, task in enumerate(siblings) if task.id == task_id), -1)
        destination = max(0, min(destination, len(siblings) - 1))
        if current < 0 or current == destination:
            return False

        siblings.insert(destination, siblings.pop(current))
        if source.parent:
            positions = [
                index for index, task in enumerate(data.steps)
                if task.parent == source.parent
            ]
            for index, task in zip(positions, siblings):
                data.steps[index] = task
        else:
            groups = {
                task.id: [task] + [child for child in data.steps if child.parent == task.id]
                for task in siblings
            }
            data.steps = [task for sibling in siblings for task in groups[sibling.id]]

        self.service.update(data)
        self.reload()
        append_window_event(
            self.service.path,
            "task.moved",
            {"taskId": task_id, "position": destination},
        )
        return True

    def _sibling_position(self, task_id: str) -> tuple[int, int]:
        task = next((item for item in self.tasks if item.id == task_id), None)
        if task is None:
            return -1, 0
        siblings = [item for item in self.tasks if item.parent == task.parent]
        return next((index for index, item in enumerate(siblings) if item.id == task_id), -1), len(siblings)

    @Slot(str, result=bool)
    def canMoveTaskUp(self, task_id: str) -> bool:
        position, _ = self._sibling_position(task_id)
        return position > 0

    @Slot(str, result=bool)
    def canMoveTaskDown(self, task_id: str) -> bool:
        position, count = self._sibling_position(task_id)
        return 0 <= position < count - 1

    @Slot(str)
    def moveTaskToTop(self, task_id: str) -> None:
        self._move_task_to_sibling_index(task_id, 0)

    @Slot(str)
    def moveTaskUp(self, task_id: str) -> None:
        position, _ = self._sibling_position(task_id)
        if position > 0:
            self._move_task_to_sibling_index(task_id, position - 1)

    @Slot(str)
    def moveTaskDown(self, task_id: str) -> None:
        position, count = self._sibling_position(task_id)
        if 0 <= position < count - 1:
            self._move_task_to_sibling_index(task_id, position + 1)

    @Slot(str, int)
    def addTask(self, text: str, level: int) -> None:
        if text.strip():
            self.service.add(text, level)
            self.reload()

    @Slot()
    def clearDone(self) -> None:
        self.service.clear_done()
        self.reload()

    @Slot()
    def clearAll(self) -> None:
        self.service.clear()
        self.reload()

    @Slot(result=str)
    def copyAllText(self) -> str:
        lines = []
        top_numbers: dict[str, int] = {}
        child_numbers: dict[str, int] = {}
        for task in self.tasks:
            if not task.parent:
                top_numbers[task.id] = len(top_numbers) + 1
                child_numbers[task.id] = 0
                number = f"{top_numbers[task.id]}."
            else:
                parent_number = top_numbers.get(task.parent, 0)
                child_numbers[task.parent] = child_numbers.get(task.parent, 0) + 1
                number = f"{parent_number}-{child_numbers[task.parent]}"
            marker = {"todo": "[ ]", "doing": "[>]", "done": "[x]"}.get(task.status, "[ ]")
            lines.append(f"{marker} {number} {task.text}")
        return "\n".join(lines)

    @Slot()
    def copyAll(self) -> None:
        QGuiApplication.clipboard().setText(self.copyAllText())


class QuickCommandListModel(QAbstractListModel):
    IdRole = int(Qt.ItemDataRole.UserRole) + 101
    LabelRole = IdRole + 1
    TextRole = IdRole + 2
    UsesRole = IdRole + 3
    changed = Signal()

    def __init__(self, path: Path) -> None:
        super().__init__()
        self.path = path
        self.document = load_quick_commands(path)
        self._editing = False

    @property
    def is_editing(self) -> bool:
        return self._editing

    @Slot(bool)
    def setEditing(self, value: bool) -> None:
        self._editing = value

    @Property(int, notify=changed)
    def count(self) -> int:
        return len(self.document.items)

    def roleNames(self) -> dict[int, bytes]:
        return {
            self.IdRole: b"commandId",
            self.LabelRole: b"label",
            self.TextRole: b"commandText",
            self.UsesRole: b"uses",
        }

    def rowCount(self, parent: QModelIndex = QModelIndex()) -> int:
        return 0 if parent.isValid() else len(self.document.items)

    def data(self, index: QModelIndex, role: int = int(Qt.ItemDataRole.DisplayRole)):
        if not index.isValid() or not 0 <= index.row() < len(self.document.items):
            return None
        item = self.document.items[index.row()]
        return {
            self.IdRole: item.id,
            self.LabelRole: item.label,
            self.TextRole: item.text,
            self.UsesRole: item.uses,
        }.get(role)

    def reload(self) -> None:
        current = load_quick_commands(self.path)
        if current == self.document:
            return
        self.beginResetModel()
        self.document = current
        self.endResetModel()
        self.changed.emit()

    def _save(self) -> None:
        save_quick_commands(self.path, self.document)
        self.beginResetModel()
        self.document = load_quick_commands(self.path)
        self.endResetModel()
        self.changed.emit()

    @Slot(str, str)
    def addCommand(self, label: str, text: str) -> None:
        text = text.strip()
        if not text:
            return
        label = label.strip() or text.splitlines()[0][:18]
        self.document = load_quick_commands(self.path)
        self.document.items.append(QuickCommand(secrets.token_hex(3), label, text))
        self._save()

    @Slot(str, str)
    def updateCommandText(self, command_id: str, text: str) -> None:
        self.document = load_quick_commands(self.path)
        item = next((item for item in self.document.items if item.id == command_id), None)
        if item and text.strip():
            item.text = text.strip()
            self._save()

    @Slot(str, str)
    def updateCommandLabel(self, command_id: str, label: str) -> None:
        self.document = load_quick_commands(self.path)
        item = next((item for item in self.document.items if item.id == command_id), None)
        if item and label.strip():
            item.label = label.strip()
            self._save()

    @Slot(str)
    def removeCommand(self, command_id: str) -> None:
        self.document = load_quick_commands(self.path)
        self.document.items = [item for item in self.document.items if item.id != command_id]
        self._save()

    @Slot(str)
    def useCommand(self, command_id: str) -> None:
        self.document = load_quick_commands(self.path)
        item = next((item for item in self.document.items if item.id == command_id), None)
        if not item:
            return
        item.uses += 1
        item.last_used = datetime.now().astimezone().isoformat(timespec="seconds")
        self.document.items.sort(key=lambda command: -command.uses)
        from .paste import paste_into_chat
        paste_into_chat(item.text)
        self._save()
