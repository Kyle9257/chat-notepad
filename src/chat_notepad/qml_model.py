"""Qt list model bridging persisted tasks to Qt Quick."""

from __future__ import annotations

from PySide6.QtCore import QAbstractListModel, QModelIndex, Property, Qt, Slot, Signal
from PySide6.QtGui import QGuiApplication

from .service import NotepadService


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
        self.beginResetModel()
        self._notepad = self.service.read()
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

    @Slot(str)
    def setNotes(self, value: str) -> None:
        self._notepad = self.service.read()
        self._notepad.notes = value
        self.service.update(self._notepad)
        self._notepad = self.service.read()
        self.fieldsChanged.emit()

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

    @Slot(str)
    def cycleStatus(self, task_id: str) -> None:
        task = next((item for item in self.tasks if item.id == task_id), None)
        if task is None:
            return
        following = {"todo": "doing", "doing": "done", "done": "todo"}[task.status]
        self.service.set_status(task_id, following)
        self.reload()

    @Slot(str, str)
    def setStatus(self, task_id: str, status: str) -> None:
        if status in {"todo", "doing", "done"}:
            self.service.set_status(task_id, status)
            self.reload()

    @Slot(str)
    def removeTask(self, task_id: str) -> None:
        data = self.service.read()
        data.steps = [task for task in data.steps if task.id != task_id and task.parent != task_id]
        self.service.update(data)
        self.reload()

    @Slot(str)
    def addTask(self, text: str) -> None:
        if text.strip():
            self.service.add(text)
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
        for index, task in enumerate(self.tasks, 1):
            marker = {"todo": "[ ]", "doing": "[>]", "done": "[x]"}.get(task.status, "[ ]")
            lines.append(f"{marker} {index}. {task.text}")
        return "\n".join(lines)

    @Slot()
    def copyAll(self) -> None:
        QGuiApplication.clipboard().setText(self.copyAllText())
