from __future__ import annotations

from pathlib import Path
import tempfile
import unittest

from chat_notepad.service import NotepadService


class NotepadServiceLevelTests(unittest.TestCase):
    def test_add_maps_exclamation_prefixes_to_display_levels(self) -> None:
        with tempfile.TemporaryDirectory() as directory:
            service = NotepadService(Path(directory) / "notepad.json")

            for prefix, expected_level in (("", 1), ("!", 2), ("!!", 3), ("!!!", 3)):
                with self.subTest(prefix=prefix or "(none)"):
                    task = service.add(f"{prefix}sample")

                    self.assertEqual(task.level, expected_level)
                    self.assertEqual(task.text, "sample")

    def test_subtasks_use_prefix_level_or_inherit_parent_level(self) -> None:
        with tempfile.TemporaryDirectory() as directory:
            service = NotepadService(Path(directory) / "notepad.json")
            parent = service.add("parent")
            service.set_level(parent.id, 3)

            subtasks = service.add_subtasks(
                parent.id,
                ["plain", "!general", "!!key change", "!!!refactor"],
            )

            self.assertEqual([task.level for task in subtasks], [3, 2, 3, 3])
            self.assertEqual(
                [task.text for task in subtasks],
                ["plain", "general", "key change", "refactor"],
            )

    def test_explicit_level_avoids_requiring_a_prefix(self) -> None:
        with tempfile.TemporaryDirectory() as directory:
            service = NotepadService(Path(directory) / "notepad.json")

            parent = service.add("parent", 3)
            child = service.add_subtasks(parent.id, ["child"], 2)[0]

            self.assertEqual((parent.text, parent.level), ("parent", 3))
            self.assertEqual((child.text, child.level), ("child", 2))

    def test_fourth_level_is_rejected_by_service(self) -> None:
        with tempfile.TemporaryDirectory() as directory:
            service = NotepadService(Path(directory) / "notepad.json")

            with self.assertRaisesRegex(ValueError, "1-3"):
                service.add("invalid", 4)


if __name__ == "__main__":
    unittest.main()
