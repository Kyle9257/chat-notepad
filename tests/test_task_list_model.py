from __future__ import annotations

from pathlib import Path
import json
import tempfile
import unittest

from PySide6.QtCore import QCoreApplication

from chat_notepad.qml_model import TaskListModel
from chat_notepad.service import NotepadService


class TaskListModelStatusTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls) -> None:
        cls.app = QCoreApplication.instance() or QCoreApplication([])

    def test_status_changes_update_rows_without_resetting_the_model(self) -> None:
        with tempfile.TemporaryDirectory() as directory:
            service = NotepadService(Path(directory) / "notepad.json")
            service.add("first")
            second = service.add("second")
            model = TaskListModel(service)
            resets: list[bool] = []
            changed_rows: list[int] = []
            model.modelAboutToBeReset.connect(lambda: resets.append(True))
            model.dataChanged.connect(lambda first, last, roles: changed_rows.append(first.row()))

            model.setStatus(second.id, "doing")

            self.assertEqual(resets, [])
            self.assertEqual([model.statusAt(row) for row in range(model.count)], ["todo", "doing"])
            self.assertCountEqual(changed_rows, [0, 1])

            model.setStatus(second.id, "done")

            self.assertEqual(resets, [])
            self.assertEqual(model.statusAt(1), "done")
            self.assertEqual(model.completed, 1)

    def test_window_changes_append_structured_host_events(self) -> None:
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory) / "notepad.json"
            service = NotepadService(path)
            task = service.add("first")
            model = TaskListModel(service)

            model.setStatus(task.id, "done")

            events = Path(str(path) + ".events.jsonl").read_text(encoding="utf-8").splitlines()
            event = json.loads(events[-1])
            self.assertEqual(event["type"], "task.status.changed")
            self.assertEqual(event["payload"], {"taskId": task.id, "status": "done"})


if __name__ == "__main__":
    unittest.main()
