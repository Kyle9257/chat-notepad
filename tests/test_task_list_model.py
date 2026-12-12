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
            self.assertRegex(event["id"], r"^[0-9a-f]{32}$")
            self.assertEqual(event["type"], "task.status.changed")
            self.assertEqual(event["payload"], {"taskId": task.id, "status": "done"})

    def test_context_menu_reordering_keeps_parent_groups_together(self) -> None:
        with tempfile.TemporaryDirectory() as directory:
            service = NotepadService(Path(directory) / "notepad.json")
            first = service.add("first")
            child = service.add_subtasks(first.id, ["child"])[0]
            second = service.add("second")
            third = service.add("third")
            model = TaskListModel(service)

            model.moveTaskToTop(third.id)
            self.assertEqual([task.id for task in model.tasks], [third.id, first.id, child.id, second.id])

            model.moveTaskDown(first.id)
            self.assertEqual([task.id for task in model.tasks], [third.id, second.id, first.id, child.id])

            model.moveTaskUp(first.id)
            self.assertEqual([task.id for task in model.tasks], [third.id, first.id, child.id, second.id])

    def test_child_reordering_stays_within_its_parent(self) -> None:
        with tempfile.TemporaryDirectory() as directory:
            service = NotepadService(Path(directory) / "notepad.json")
            parent = service.add("parent")
            first = service.add_subtasks(parent.id, ["first"])[0]
            second = service.add_subtasks(parent.id, ["second"])[0]
            model = TaskListModel(service)

            self.assertTrue(model.canMoveTaskDown(first.id))
            self.assertFalse(model.canMoveTaskUp(first.id))
            model.moveTaskDown(first.id)

            self.assertEqual([task.id for task in model.tasks], [parent.id, second.id, first.id])

    def test_drag_reordering_moves_to_the_target_position_in_both_directions(self) -> None:
        with tempfile.TemporaryDirectory() as directory:
            service = NotepadService(Path(directory) / "notepad.json")
            first = service.add("first")
            second = service.add("second")
            third = service.add("third")
            model = TaskListModel(service)

            model.moveTask(second.id, first.id)
            self.assertEqual([task.id for task in model.tasks], [second.id, first.id, third.id])

            model.moveTask(second.id, third.id)
            self.assertEqual([task.id for task in model.tasks], [first.id, third.id, second.id])


if __name__ == "__main__":
    unittest.main()
